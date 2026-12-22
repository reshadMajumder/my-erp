package com.myerp.my_erp

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.hypot

class AiOverlayService : Service() {
    companion object {
        const val ACTION_SHOW = "com.myerp.my_erp.ACTION_SHOW_BUBBLE"
        const val ACTION_HIDE = "com.myerp.my_erp.ACTION_HIDE_BUBBLE"
        const val ACTION_INCOMING_MESSAGE = "com.myerp.my_erp.ACTION_INCOMING_BUBBLE_MSG"

        const val EXTRA_UNREAD_COUNT = "extra_unread_count"
        const val EXTRA_PREVIEW_TEXT = "extra_preview_text"
        const val EXTRA_PLAY_TONE = "extra_play_tone"
        const val EXTRA_OPEN_AI_CHAT = "open_ai_chat"

        private const val CHANNEL_ID = "ai_overlay_service"
        private const val NOTIFICATION_ID = 77101
        private const val PREVIEW_AUTO_HIDE_MS = 7000L

        fun showIntent(
            context: Context,
            unreadCount: Int,
            previewText: String = "",
            playTone: Boolean = false,
        ): Intent = Intent(context, AiOverlayService::class.java).apply {
            action = ACTION_SHOW
            putExtra(EXTRA_UNREAD_COUNT, unreadCount)
            putExtra(EXTRA_PREVIEW_TEXT, previewText)
            putExtra(EXTRA_PLAY_TONE, playTone)
        }

        fun incomingMessageIntent(
            context: Context,
            unreadCount: Int,
            previewText: String,
        ): Intent = Intent(context, AiOverlayService::class.java).apply {
            action = ACTION_INCOMING_MESSAGE
            putExtra(EXTRA_UNREAD_COUNT, unreadCount)
            putExtra(EXTRA_PREVIEW_TEXT, previewText)
            putExtra(EXTRA_PLAY_TONE, true)
        }

        fun hideIntent(context: Context): Intent =
            Intent(context, AiOverlayService::class.java).apply {
                action = ACTION_HIDE
            }
    }

    private lateinit var windowManager: WindowManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private var hidePreviewRunnable: Runnable? = null

    private var bubbleView: FrameLayout? = null
    private var bubbleParams: WindowManager.LayoutParams? = null
    private var badgeView: TextView? = null

    private var previewView: LinearLayout? = null
    private var previewParams: WindowManager.LayoutParams? = null

    private var dismissView: LinearLayout? = null
    private var dismissCircle: FrameLayout? = null
    private var dismissParams: WindowManager.LayoutParams? = null
    private var isHoveringDismiss = false
    private var didVibrateHover = false

    private var currentUnread = 0
    private var snapAnimator: ValueAnimator? = null

    private fun dp(value: Int): Int = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP,
        value.toFloat(),
        resources.displayMetrics,
    ).toInt()

    private fun overlayWindowType(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        ensureServiceNotificationChannel()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: ACTION_SHOW
        if (action == ACTION_HIDE) {
            removeAllViews()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
            stopSelf()
            return START_NOT_STICKY
        }

        if (!Settings.canDrawOverlays(this)) {
            stopSelf()
            return START_NOT_STICKY
        }

        startAsForeground()

        val unread = intent?.getIntExtra(EXTRA_UNREAD_COUNT, AiBubblePrefs.getUnreadCount(this))
            ?: AiBubblePrefs.getUnreadCount(this)
        val preview = intent?.getStringExtra(EXTRA_PREVIEW_TEXT)?.trim() ?: ""
        val playTone = intent?.getBooleanExtra(EXTRA_PLAY_TONE, false) ?: false

        currentUnread = unread.coerceAtLeast(0)
        AiBubblePrefs.setUnreadCount(this, currentUnread)
        if (action == ACTION_INCOMING_MESSAGE) {
            AiBubblePrefs.setUserDismissed(this, false)
        }
        if (preview.isNotEmpty()) {
            AiBubblePrefs.setLastPreview(this, preview)
        }

        ensureBubbleAttached()
        updateBadge(currentUnread)

        if (preview.isNotEmpty()) {
            showPreviewPill(preview)
        }
        if (playTone) {
            playMessageTone()
        }

        return START_STICKY
    }

    private fun ensureServiceNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            val channel = NotificationChannel(
                CHANNEL_ID,
                "AI Floating Chat Head",
                NotificationManager.IMPORTANCE_MIN,
            ).apply {
                description = "Keeps the AI Chief of Staff Messenger bubble ready over other apps"
                setShowBadge(false)
                setSound(null, null)
                enableVibration(false)
            }
            manager.createNotificationChannel(channel)
        }
    }

    private fun startAsForeground() {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            this.flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_OPEN_AI_CHAT, true)
        }
        val openPi = PendingIntent.getActivity(
            this,
            7701,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val hidePi = PendingIntent.getService(
            this,
            7702,
            hideIntent(this),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val notification = builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("AI Chief of Staff is active")
            .setContentText("Tap bubble to open chat • Drag to bottom × to hide")
            .setOngoing(true)
            .setContentIntent(openPi)
            .addAction(
                Notification.Action.Builder(null, "Hide", hidePi).build(),
            )
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun ensureBubbleAttached() {
        if (bubbleView != null) return

        val bubbleSize = dp(58)
        val containerSize = dp(66) // Extra room for top-right badge
        val screenW = resources.displayMetrics.widthPixels
        val screenH = resources.displayMetrics.heightPixels

        val root = FrameLayout(this)

        val circle = FrameLayout(this).apply {
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.parseColor("#4F46E5"), Color.parseColor("#7C3AED")),
            ).apply {
                shape = GradientDrawable.OVAL
                setStroke(dp(2), Color.parseColor("#CCFFFFFF"))
            }
            elevation = dp(8).toFloat()
            addView(
                SparkleIconView(this@AiOverlayService),
                FrameLayout.LayoutParams(dp(28), dp(28), Gravity.CENTER),
            )
        }

        val circleLp = FrameLayout.LayoutParams(bubbleSize, bubbleSize, Gravity.BOTTOM or Gravity.START)
        root.addView(circle, circleLp)

        val badge = TextView(this).apply {
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            minWidth = dp(20)
            setPadding(dp(5), dp(1), dp(5), dp(1))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(10).toFloat()
                setColor(Color.parseColor("#E11D48"))
                setStroke(dp(2), Color.WHITE)
            }
            visibility = View.GONE
        }
        val badgeLp = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.WRAP_CONTENT,
            dp(20),
            Gravity.TOP or Gravity.END,
        )
        root.addView(badge, badgeLp)
        badgeView = badge

        val params = WindowManager.LayoutParams(
            containerSize,
            containerSize,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = screenW - containerSize - dp(10)
            y = (screenH * 0.28f).toInt()
        }

        var initialX = 0
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f
        var downTime = 0L
        var movedBeyondTap = false

        root.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    snapAnimator?.cancel()
                    initialX = params.x
                    initialY = params.y
                    initialTouchX = event.rawX
                    initialTouchY = event.rawY
                    downTime = System.currentTimeMillis()
                    movedBeyondTap = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - initialTouchX
                    val dy = event.rawY - initialTouchY
                    if (!movedBeyondTap && hypot(dx.toDouble(), dy.toDouble()) > dp(10)) {
                        movedBeyondTap = true
                        hidePreviewPill()
                        showDismissTarget()
                    }
                    if (movedBeyondTap) {
                        params.x = (initialX + dx.toInt())
                            .coerceIn(-dp(4), screenW - containerSize + dp(4))
                        params.y = (initialY + dy.toInt())
                            .coerceIn(dp(24), screenH - containerSize)
                        try {
                            windowManager.updateViewLayout(root, params)
                        } catch (_: Exception) {
                        }
                        updateDismissHover(params.x + containerSize / 2, params.y + containerSize / 2)
                    }
                    true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    val duration = System.currentTimeMillis() - downTime
                    if (!movedBeyondTap && duration < 280L) {
                        openMainAppChat()
                    } else if (isHoveringDismiss) {
                        vibrate(40L)
                        AiBubblePrefs.setUserDismissed(this@AiOverlayService, true)
                        removeAllViews()
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            stopForeground(STOP_FOREGROUND_REMOVE)
                        } else {
                            @Suppress("DEPRECATION")
                            stopForeground(true)
                        }
                        stopSelf()
                    } else {
                        hideDismissTarget()
                        snapToNearestEdge(root, params, containerSize, screenW)
                    }
                    true
                }
                else -> false
            }
        }

        try {
            windowManager.addView(root, params)
            bubbleView = root
            bubbleParams = params
        } catch (_: Exception) {
            stopSelf()
        }
    }

    private fun updateBadge(count: Int) {
        val badge = badgeView ?: return
        if (count <= 0) {
            badge.visibility = View.GONE
        } else {
            badge.text = if (count > 9) "9+" else count.toString()
            badge.visibility = View.VISIBLE
        }
    }

    private fun showPreviewPill(text: String) {
        hidePreviewPill()
        val bp = bubbleParams ?: return
        val screenW = resources.displayMetrics.widthPixels
        val pillWidth = (screenW * 0.68f).toInt().coerceAtMost(dp(270))

        val pill = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12), dp(9), dp(12), dp(9))
            elevation = dp(8).toFloat()
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(14).toFloat()
                setColor(Color.parseColor("#F51E293B"))
                setStroke(dp(1), Color.parseColor("#55FFFFFF"))
            }
            addView(TextView(this@AiOverlayService).apply {
                this.text = "AI Chief of Staff"
                setTextColor(Color.parseColor("#C4B5FD"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
                typeface = Typeface.DEFAULT_BOLD
            })
            addView(TextView(this@AiOverlayService).apply {
                this.text = text
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                maxLines = 2
                ellipsize = TextUtils.TruncateAt.END
            })
            setOnClickListener { openMainAppChat() }
        }

        val bubbleCenterX = bp.x + dp(33)
        val isOnRight = bubbleCenterX >= screenW / 2
        val targetX = if (isOnRight) {
            (bp.x - pillWidth - dp(8)).coerceAtLeast(dp(10))
        } else {
            (bp.x + dp(70)).coerceAtMost(screenW - pillWidth - dp(10))
        }

        val lp = WindowManager.LayoutParams(
            pillWidth,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = targetX
            y = bp.y + dp(4)
        }

        try {
            windowManager.addView(pill, lp)
            previewView = pill
            previewParams = lp
            val runnable = Runnable { hidePreviewPill() }
            hidePreviewRunnable = runnable
            mainHandler.postDelayed(runnable, PREVIEW_AUTO_HIDE_MS)
        } catch (_: Exception) {
        }
    }

    private fun hidePreviewPill() {
        hidePreviewRunnable?.let { mainHandler.removeCallbacks(it) }
        hidePreviewRunnable = null
        previewView?.let {
            try {
                windowManager.removeView(it)
            } catch (_: Exception) {
            }
        }
        previewView = null
        previewParams = null
    }

    private fun showDismissTarget() {
        if (dismissView != null) return
        val wrapper = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
        }

        val circleSize = dp(68)
        val circle = FrameLayout(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#CC1E293B"))
                setStroke(dp(2), Color.parseColor("#CCFFFFFF"))
            }
            addView(
                TextView(this@AiOverlayService).apply {
                    text = "×"
                    setTextColor(Color.WHITE)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 28f)
                    gravity = Gravity.CENTER
                    typeface = Typeface.DEFAULT_BOLD
                },
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    Gravity.CENTER,
                ),
            )
        }
        wrapper.addView(circle, LinearLayout.LayoutParams(circleSize, circleSize))
        wrapper.addView(
            TextView(this).apply {
                text = "Drop to close"
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
                typeface = Typeface.DEFAULT_BOLD
                setPadding(dp(8), dp(4), dp(8), dp(2))
                setShadowLayer(4f, 0f, 1f, Color.BLACK)
            },
        )

        val lp = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            y = dp(44)
        }

        try {
            windowManager.addView(wrapper, lp)
            dismissView = wrapper
            dismissCircle = circle
            dismissParams = lp
            isHoveringDismiss = false
            didVibrateHover = false
        } catch (_: Exception) {
        }
    }

    private fun updateDismissHover(bubbleCenterX: Int, bubbleCenterY: Int) {
        val circle = dismissCircle ?: return
        val screenW = resources.displayMetrics.widthPixels
        val screenH = resources.displayMetrics.heightPixels
        val targetX = screenW / 2
        val targetY = screenH - dp(44) - dp(54)

        val dist = hypot((bubbleCenterX - targetX).toDouble(), (bubbleCenterY - targetY).toDouble())
        val hovering = dist <= dp(90)
        if (hovering == isHoveringDismiss) return

        isHoveringDismiss = hovering
        if (hovering) {
            if (!didVibrateHover) {
                vibrate(30L)
                didVibrateHover = true
            }
            circle.animate().scaleX(1.22f).scaleY(1.22f).setDuration(120).start()
            (circle.background as? GradientDrawable)?.setColor(Color.parseColor("#E11D48"))
        } else {
            didVibrateHover = false
            circle.animate().scaleX(1.0f).scaleY(1.0f).setDuration(120).start()
            (circle.background as? GradientDrawable)?.setColor(Color.parseColor("#CC1E293B"))
        }
    }

    private fun hideDismissTarget() {
        dismissView?.let {
            try {
                windowManager.removeView(it)
            } catch (_: Exception) {
            }
        }
        dismissView = null
        dismissCircle = null
        dismissParams = null
        isHoveringDismiss = false
        didVibrateHover = false
    }

    private fun snapToNearestEdge(
        view: View,
        params: WindowManager.LayoutParams,
        containerSize: Int,
        screenW: Int,
    ) {
        val targetX = if (params.x + containerSize / 2 < screenW / 2) {
            dp(10)
        } else {
            screenW - containerSize - dp(10)
        }
        snapAnimator?.cancel()
        snapAnimator = ValueAnimator.ofInt(params.x, targetX).apply {
            duration = 200L
            interpolator = DecelerateInterpolator()
            addUpdateListener { anim ->
                params.x = anim.animatedValue as Int
                try {
                    windowManager.updateViewLayout(view, params)
                } catch (_: Exception) {
                }
            }
            start()
        }
    }

    private fun openMainAppChat() {
        val launch = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_OPEN_AI_CHAT, true)
        }
        startActivity(launch)
        removeAllViews()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun playMessageTone() {
        try {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            val ringtone = RingtoneManager.getRingtone(applicationContext, uri)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                ringtone?.audioAttributes = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            }
            ringtone?.play()
        } catch (_: Exception) {
        }
        vibrate(120L)
    }

    private fun vibrate(durationMs: Long) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                vm?.defaultVibrator?.vibrate(
                    VibrationEffect.createOneShot(durationMs, VibrationEffect.DEFAULT_AMPLITUDE),
                )
            } else {
                @Suppress("DEPRECATION")
                val v = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    v?.vibrate(
                        VibrationEffect.createOneShot(durationMs, VibrationEffect.DEFAULT_AMPLITUDE),
                    )
                } else {
                    @Suppress("DEPRECATION")
                    v?.vibrate(durationMs)
                }
            }
        } catch (_: Exception) {
        }
    }

    private fun removeAllViews() {
        snapAnimator?.cancel()
        snapAnimator = null
        hidePreviewPill()
        hideDismissTarget()
        bubbleView?.let {
            try {
                windowManager.removeView(it)
            } catch (_: Exception) {
            }
        }
        bubbleView = null
        bubbleParams = null
        badgeView = null
    }

    override fun onDestroy() {
        removeAllViews()
        super.onDestroy()
    }

    private class SparkleIconView(context: Context) : View(context) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.FILL
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val w = width.toFloat()
            val h = height.toFloat()
            val cx = w * 0.46f
            val cy = h * 0.52f
            val outer = w * 0.40f
            val inner = w * 0.13f

            val mainStar = Path().apply {
                moveTo(cx, cy - outer)
                quadTo(cx + inner, cy - inner, cx + outer, cy)
                quadTo(cx + inner, cy + inner, cx, cy + outer)
                quadTo(cx - inner, cy + inner, cx - outer, cy)
                quadTo(cx - inner, cy - inner, cx, cy - outer)
                close()
            }
            canvas.drawPath(mainStar, paint)

            val sx = w * 0.80f
            val sy = h * 0.22f
            val sOuter = w * 0.14f
            val sInner = w * 0.05f
            val smallStar = Path().apply {
                moveTo(sx, sy - sOuter)
                quadTo(sx + sInner, sy - sInner, sx + sOuter, sy)
                quadTo(sx + sInner, sy + sInner, sx, sy + sOuter)
                quadTo(sx - sInner, sy + sInner, sx - sOuter, sy)
                quadTo(sx - sInner, sy - sInner, sx, sy - sOuter)
                close()
            }
            canvas.drawPath(smallStar, paint)
        }
    }
}
