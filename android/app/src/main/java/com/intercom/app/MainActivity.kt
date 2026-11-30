package com.intercom.app

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.SystemClock
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.Switch
import android.widget.TextView

/** Same palette as the iOS app's `Theme`. */
private object Theme {
    val bg = Color.parseColor("#090B0F")
    val panel = Color.parseColor("#161920")
    val panelHi = Color.parseColor("#21252E")
    val accent = Color.parseColor("#FFB021")
    val text = Color.parseColor("#EDF0F5")
    val sub = Color.parseColor("#858FA1")
    val live = Color.parseColor("#38E085")
    val danger = Color.parseColor("#FA5954")
    val yellow = Color.parseColor("#FAD133")
    val orange = Color.parseColor("#FF8C26")

    fun signal(level: SignalLevel): Int = when (level) {
        SignalLevel.SEARCHING -> sub
        SignalLevel.STRONG -> live
        SignalLevel.FAIR -> yellow
        SignalLevel.WEAK -> orange
        SignalLevel.POOR -> danger
    }
}

class MainActivity : Activity() {

    private lateinit var engine: IntercomEngine
    private lateinit var root: FrameLayout
    private lateinit var settings: View

    private lateinit var statusDot: View
    private lateinit var statusText: TextView
    private lateinit var signalCard: LinearLayout
    private lateinit var signalBars: SignalBars
    private lateinit var signalTitle: TextView
    private lateinit var signalHint: TextView
    private lateinit var peerRow: LinearLayout
    private lateinit var channelChipText: TextView
    private lateinit var talk: TalkView
    private lateinit var pttButton: TextView
    private lateinit var openButton: TextView
    private lateinit var muteButton: TextView
    private lateinit var listenButton: TextView

    private lateinit var infoStatus: TextView
    private lateinit var infoDevices: TextView
    private lateinit var infoChannel: TextView
    private lateinit var channelInput: EditText
    private lateinit var nameInput: EditText
    private val chipViews = mutableMapOf<String, TextView>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.statusBarColor = Theme.bg
        window.navigationBarColor = Theme.bg

        engine = IntercomEngine(this) { refresh() }

        root = FrameLayout(this).apply { setBackgroundColor(Theme.bg) }
        root.addView(buildMain(), FrameLayout.LayoutParams(-1, -1))
        settings = buildSettings().also { it.visibility = View.GONE }
        root.addView(settings, FrameLayout.LayoutParams(-1, -1))
        setContentView(root)

        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
            engine.start()
        } else {
            requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 1)
        }
        refresh()
    }

    override fun onRequestPermissionsResult(code: Int, perms: Array<out String>, results: IntArray) {
        if (results.isNotEmpty() && results[0] == PackageManager.PERMISSION_GRANTED) {
            engine.start()
        } else {
            statusText.text = "Microphone permission is required"
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (settings.visibility == View.VISIBLE) closeSettings() else super.onBackPressed()
    }

    override fun onDestroy() {
        engine.stop()
        super.onDestroy()
    }

    // ---- helpers ---------------------------------------------------------------

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()
    private fun dpf(v: Float) = v * resources.displayMetrics.density

    private fun shape(color: Int, radiusDp: Int, strokeColor: Int = 0, strokeDp: Int = 0) =
        GradientDrawable().apply {
            setColor(color)
            cornerRadius = dpf(radiusDp.toFloat())
            if (strokeDp > 0) setStroke(dp(strokeDp), strokeColor)
        }

    private fun text(
        value: String, size: Float, color: Int = Theme.text, bold: Boolean = false, rounded: Boolean = true
    ) = TextView(this).apply {
        text = value
        textSize = size
        setTextColor(color)
        includeFontPadding = false
        typeface = if (bold) Typeface.create("sans-serif-medium", Typeface.BOLD) else Typeface.DEFAULT
    }

    private fun lp(w: Int = -1, h: Int = -2, top: Int = 0, bottom: Int = 0, weight: Float = 0f) =
        LinearLayout.LayoutParams(w, h, weight).apply {
            topMargin = dp(top)
            bottomMargin = dp(bottom)
        }

    private fun circleButton(label: String): TextView = TextView(this).apply {
        text = label
        textSize = 17f
        gravity = Gravity.CENTER
        setTextColor(Theme.text)
        background = shape(Theme.panel, 21)
        layoutParams = LinearLayout.LayoutParams(dp(42), dp(42))
    }

    // ---- main screen -----------------------------------------------------------

    private fun buildMain(): View {
        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(18), dp(40), dp(18), dp(18))
        }

        // Header
        val header = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
        val titleCol = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        titleCol.addView(text("I N T E R C O M", 19f, Theme.text, true))
        val statusRow = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, dp(5), 0, 0)
        }
        statusDot = View(this).apply { background = shape(Theme.sub, 3) }
        statusRow.addView(statusDot, LinearLayout.LayoutParams(dp(6), dp(6)).apply { rightMargin = dp(6) })
        statusText = text("Starting…", 11f, Theme.sub)
        statusRow.addView(statusText)
        titleCol.addView(statusRow)
        header.addView(titleCol, LinearLayout.LayoutParams(0, -2, 1f))
        val gear = circleButton("⚙").apply { setOnClickListener { openSettings() } }
        header.addView(gear)
        col.addView(header, lp())

        // Signal card
        signalCard = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), dp(14), dp(16), dp(14))
        }
        signalBars = SignalBars(this)
        signalCard.addView(signalBars, LinearLayout.LayoutParams(dp(68), dp(52)).apply { rightMargin = dp(16) })
        val sigText = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        signalTitle = text("Searching…", 22f, Theme.sub, true)
        signalHint = text("Looking for nearby devices", 13f, Theme.text, true)
        signalHint.setPadding(0, dp(3), 0, 0)
        sigText.addView(signalTitle)
        sigText.addView(signalHint)
        signalCard.addView(sigText, LinearLayout.LayoutParams(0, -2, 1f))
        col.addView(signalCard, lp(top = 14))

        // Peer strip
        val strip = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
        channelChipText = text("", 11f, Theme.accent, true).apply {
            setPadding(dp(10), dp(7), dp(10), dp(7))
            background = shape(Color.argb(30, 255, 176, 33), 20)
            setOnClickListener { openSettings() }
        }
        strip.addView(channelChipText, LinearLayout.LayoutParams(-2, -2).apply { rightMargin = dp(8) })
        val scroll = HorizontalScrollView(this).apply { isHorizontalScrollBarEnabled = false }
        peerRow = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
        scroll.addView(peerRow)
        strip.addView(scroll, LinearLayout.LayoutParams(0, -2, 1f))
        col.addView(strip, lp(top = 14))

        col.addView(View(this), lp(0, 0, weight = 1f))

        // Talk button
        talk = TalkView(this).apply {
            onPress = { if (engine.openMic) engine.toggleMute() else engine.beginTransmit() }
            onRelease = { if (!engine.openMic) engine.endTransmit() }
        }
        col.addView(talk, LinearLayout.LayoutParams(dp(290), dp(290)).apply { gravity = Gravity.CENTER_HORIZONTAL })

        col.addView(View(this), lp(0, 0, weight = 1f))

        // Mode selector
        val modes = LinearLayout(this).apply {
            background = shape(Theme.panel, 20)
            setPadding(dp(4), dp(4), dp(4), dp(4))
        }
        pttButton = text("PTT", 11f, Theme.bg, true).apply {
            gravity = Gravity.CENTER
            setOnClickListener { engine.changeOpenMic(false) }
        }
        openButton = text("OPEN", 11f, Theme.sub, true).apply {
            gravity = Gravity.CENTER
            setOnClickListener { engine.changeOpenMic(true) }
        }
        modes.addView(pttButton, LinearLayout.LayoutParams(0, dp(30), 1f).apply { rightMargin = dp(6) })
        modes.addView(openButton, LinearLayout.LayoutParams(0, dp(30), 1f))
        col.addView(modes, lp(bottom = 12))

        // Mute / volume / listen
        val controls = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
        muteButton = circleButton("🎤").apply { setOnClickListener { engine.toggleMute() } }
        controls.addView(muteButton)

        val volumePill = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            background = shape(Theme.panel, 21)
            setPadding(dp(14), 0, dp(8), 0)
        }
        volumePill.addView(text("🔊", 12f, Theme.sub))
        val seek = SeekBar(this).apply {
            max = 100
            progress = (engine.volume * 100).toInt()
            progressTintList = android.content.res.ColorStateList.valueOf(Theme.accent)
            thumbTintList = android.content.res.ColorStateList.valueOf(Theme.accent)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, fromUser: Boolean) {
                    if (fromUser) engine.changeVolume(p / 100f)
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        volumePill.addView(seek, LinearLayout.LayoutParams(0, -2, 1f))
        controls.addView(volumePill, LinearLayout.LayoutParams(0, dp(42), 1f).apply {
            leftMargin = dp(10); rightMargin = dp(10)
        })

        listenButton = circleButton("👂").apply { setOnClickListener { engine.changeListening(!engine.listening) } }
        controls.addView(listenButton)
        col.addView(controls, lp())

        return col
    }

    // ---- settings --------------------------------------------------------------

    private fun card(title: String, subtitle: String?, content: View): View {
        val c = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = shape(Theme.panel, 18, Color.argb(13, 255, 255, 255), 1)
            setPadding(dp(14), dp(14), dp(14), dp(14))
        }
        c.addView(text(title, 11f, Theme.sub, true))
        if (subtitle != null) {
            c.addView(text(subtitle, 11f, Color.argb(180, 133, 143, 161)).apply { setPadding(0, dp(3), 0, 0) })
        }
        c.addView(content, lp(top = 12))
        return c
    }

    private fun input(hint: String, value: String) = EditText(this).apply {
        setText(value)
        this.hint = hint
        setTextColor(Theme.text)
        setHintTextColor(Theme.sub)
        textSize = 14f
        setSingleLine()
        imeOptions = EditorInfo.IME_ACTION_DONE
        background = shape(Theme.panelHi, 12)
        setPadding(dp(12), 0, dp(12), 0)
    }

    private fun pill(label: String, onClick: () -> Unit) = TextView(this).apply {
        text = label
        textSize = 13f
        gravity = Gravity.CENTER
        setTextColor(Theme.bg)
        typeface = Typeface.DEFAULT_BOLD
        background = shape(Theme.accent, 21)
        setPadding(dp(16), 0, dp(16), 0)
        setOnClickListener { onClick() }
    }

    private fun switchRow(label: String, checked: Boolean, onChange: (Boolean) -> Unit) = Switch(this).apply {
        text = label
        textSize = 14f
        setTextColor(Theme.text)
        isChecked = checked
        setOnCheckedChangeListener { _, on -> onChange(on) }
    }

    private fun infoRow(key: String): Pair<View, TextView> {
        val row = LinearLayout(this)
        row.addView(text(key, 13f, Theme.sub), LinearLayout.LayoutParams(0, -2, 1f))
        val v = text("", 13f, Theme.text, true)
        row.addView(v)
        return row to v
    }

    private fun buildSettings(): View {
        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Theme.bg)
        }
        val bar = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(18), dp(40), dp(18), dp(8))
        }
        bar.addView(text("Settings", 20f, Theme.text, true), LinearLayout.LayoutParams(0, -2, 1f))
        bar.addView(text("Done", 15f, Theme.accent, true).apply {
            setPadding(dp(8), dp(8), dp(8), dp(8))
            setOnClickListener { closeSettings() }
        })
        page.addView(bar)

        val body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(18), dp(6), dp(18), dp(24))
        }

        // Name
        val nameRow = LinearLayout(this)
        nameInput = input("Name", engine.name)
        nameRow.addView(nameInput, LinearLayout.LayoutParams(0, dp(42), 1f).apply { rightMargin = dp(8) })
        nameRow.addView(pill("Save") {
            engine.changeName(nameInput.text.toString())
            nameInput.setText(engine.name)
            hideKeyboard()
        }, LinearLayout.LayoutParams(-2, dp(42)))
        body.addView(card("YOUR NAME", "Other devices see this name on the peer list.", nameRow), lp())

        // Channel
        val chan = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val chanRow = LinearLayout(this)
        channelInput = input("Channel name", engine.channel)
        chanRow.addView(channelInput, LinearLayout.LayoutParams(0, dp(42), 1f).apply { rightMargin = dp(8) })
        chanRow.addView(circleButton("🎲").apply {
            background = shape(Theme.panelHi, 12)
            setOnClickListener { engine.shuffleChannel(); channelInput.setText(engine.channel) }
        }, LinearLayout.LayoutParams(dp(42), dp(42)).apply { rightMargin = dp(8) })
        chanRow.addView(pill("Join") {
            engine.applyChannel(channelInput.text.toString())
            channelInput.setText(engine.channel)
            hideKeyboard()
        }, LinearLayout.LayoutParams(-2, dp(42)))
        chan.addView(chanRow)
        chan.addView(switchRow("Follow the room's channel", engine.autoChannel) { engine.changeAutoChannel(it) },
            lp(top = 12))

        var rowLayout: LinearLayout? = null
        IntercomEngine.CHANNELS.forEachIndexed { i, name ->
            if (i % 4 == 0) {
                rowLayout = LinearLayout(this)
                chan.addView(rowLayout, lp(top = 8))
            }
            val chip = text(name, 11f, Theme.text, true).apply {
                gravity = Gravity.CENTER
                maxLines = 1
                setOnClickListener {
                    engine.applyChannel(name)
                    channelInput.setText(engine.channel)
                }
            }
            chipViews[name] = chip
            rowLayout!!.addView(chip, LinearLayout.LayoutParams(0, dp(30), 1f).apply {
                leftMargin = dp(3); rightMargin = dp(3)
            })
        }
        body.addView(card("CHANNEL", "Only devices on the same channel hear each other.", chan), lp(top = 14))

        // Audio
        val audio = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        audio.addView(switchRow("Roger beep", engine.beep) { engine.changeBeep(it) })
        audio.addView(switchRow("Listen to others", engine.listening) { engine.changeListening(it) }, lp(top = 12))
        body.addView(card("AUDIO", null, audio), lp(top = 14))

        // Radio
        val radio = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val (r1, v1) = infoRow("Status"); infoStatus = v1
        val (r2, v2) = infoRow("Devices"); infoDevices = v2
        val (r3, v3) = infoRow("Channel"); infoChannel = v3
        radio.addView(r1)
        radio.addView(r2, lp(top = 10))
        radio.addView(r3, lp(top = 10))
        radio.addView(infoRowStatic("Transport", "Wi-Fi / hotspot (UDP)"), lp(top = 10))
        body.addView(card("RADIO", null, radio), lp(top = 14))

        body.addView(TextView(this).apply {
            text = "Reconnect radio"
            textSize = 13f
            gravity = Gravity.CENTER
            setTextColor(Theme.accent)
            typeface = Typeface.DEFAULT_BOLD
            background = shape(Color.argb(30, 255, 176, 33), 22)
            setOnClickListener { engine.reconnect() }
        }, lp(h = dp(44), top = 14))

        body.addView(text(
            "Intercom 1.0 — works over a phone hotspot or the same Wi-Fi. No internet or server required.",
            11f, Theme.sub
        ).apply { gravity = Gravity.CENTER }, lp(top = 14))

        page.addView(ScrollView(this).apply { addView(body) }, LinearLayout.LayoutParams(-1, 0, 1f))
        return page
    }

    private fun infoRowStatic(key: String, value: String): View {
        val row = LinearLayout(this)
        row.addView(text(key, 13f, Theme.sub), LinearLayout.LayoutParams(0, -2, 1f))
        row.addView(text(value, 13f, Theme.text, true))
        return row
    }

    private fun openSettings() {
        nameInput.setText(engine.name)
        channelInput.setText(engine.channel)
        settings.visibility = View.VISIBLE
        refresh()
    }

    private fun closeSettings() {
        hideKeyboard()
        settings.visibility = View.GONE
    }

    private fun hideKeyboard() {
        val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
        currentFocus?.let { imm.hideSoftInputFromWindow(it.windowToken, 0) }
    }

    // ---- state -> UI -----------------------------------------------------------

    private fun refresh() {
        if (!::talk.isInitialized) return
        val sig = engine.signal
        val color = Theme.signal(sig.level)

        statusText.text = engine.status
        val anyTalking = engine.peers.any { it.talkingUntil > SystemClock.elapsedRealtime() }
        statusDot.background = shape(
            if (engine.peers.isEmpty()) Theme.sub else if (anyTalking) Theme.accent else Theme.live, 3
        )

        signalTitle.text = sig.title
        signalTitle.setTextColor(color)
        signalHint.text = sig.hint
        signalBars.set(sig.bars, color)
        signalCard.background = shape(Theme.panel, 20, Color.argb(115, Color.red(color), Color.green(color), Color.blue(color)), 2)

        channelChipText.text = "📡 ${engine.channel}"

        // Peer chips
        peerRow.removeAllViews()
        val now = SystemClock.elapsedRealtime()
        val peers = engine.peers
        if (peers.isEmpty()) {
            peerRow.addView(text("No devices yet", 11f, Theme.sub).apply {
                setPadding(dp(10), dp(7), dp(10), dp(7))
                background = shape(Theme.panel, 20)
            })
        }
        for (p in peers) {
            val same = p.channel.equals(engine.channel, true)
            val talking = p.talkingUntil > now
            val q = Signal.levelFor(p.quality(now))
            val chip = LinearLayout(this).apply {
                gravity = Gravity.CENTER_VERTICAL
                setPadding(dp(8), dp(4), dp(10), dp(4))
                background = shape(
                    Theme.panel, 18,
                    if (talking) Color.argb(150, 56, 224, 133) else Color.TRANSPARENT, 1
                )
                alpha = if (same) 1f else 0.75f
                if (!same) setOnClickListener { engine.applyChannel(p.channel) }
            }
            val initials = p.name.split(" ").filter { it.isNotEmpty() }.take(2)
                .joinToString("") { it.take(1) }.uppercase().ifEmpty { "?" }
            val avatar = FrameLayout(this)
            avatar.addView(text(initials, 9f, if (talking) Theme.bg else Theme.text, true).apply {
                gravity = Gravity.CENTER
                background = shape(if (talking) Theme.live else Theme.panelHi, 11)
            }, FrameLayout.LayoutParams(dp(22), dp(22)))
            avatar.addView(View(this).apply {
                background = shape(Theme.signal(q), 4, Theme.bg, 1)
            }, FrameLayout.LayoutParams(dp(8), dp(8), Gravity.BOTTOM or Gravity.END))
            chip.addView(avatar, LinearLayout.LayoutParams(dp(24), dp(24)).apply { rightMargin = dp(6) })

            val label = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
            label.addView(text(p.name, 11f, Theme.text, true).apply {
                maxLines = 1
                maxWidth = dp(92)
                ellipsize = android.text.TextUtils.TruncateAt.END
            })
            if (!same) label.addView(text(p.channel, 8f, Theme.accent, true))
            chip.addView(label)
            peerRow.addView(chip, LinearLayout.LayoutParams(-2, dp(32)).apply { rightMargin = dp(7) })
        }

        // Talk button
        val liveNow = if (engine.openMic) !engine.muted else engine.transmitting
        talk.live = liveNow
        talk.level = engine.level
        talk.icon = if (engine.openMic && engine.muted) "🔇" else "🎙"
        talk.label = when {
            engine.openMic -> if (engine.muted) "MUTED" else "LIVE"
            engine.transmitting -> "TALKING"
            else -> "HOLD TO TALK"
        }
        talk.invalidate()

        // Mode + controls
        val ptt = !engine.openMic
        pttButton.setTextColor(if (ptt) Theme.bg else Theme.sub)
        pttButton.background = if (ptt) shape(Theme.accent, 15) else null
        openButton.setTextColor(if (!ptt) Theme.bg else Theme.sub)
        openButton.background = if (!ptt) shape(Theme.accent, 15) else null

        muteButton.text = if (engine.muted) "🔇" else "🎤"
        muteButton.background = shape(
            if (engine.muted) Color.argb(40, 250, 89, 84) else Theme.panel, 21,
            if (engine.muted) Color.argb(128, 250, 89, 84) else Color.TRANSPARENT, 1
        )
        listenButton.text = if (engine.listening) "👂" else "🔇"
        listenButton.background = shape(
            if (!engine.listening) Color.argb(40, 250, 89, 84) else Theme.panel, 21,
            if (!engine.listening) Color.argb(128, 250, 89, 84) else Color.TRANSPARENT, 1
        )

        // Settings extras
        if (settings.visibility == View.VISIBLE) {
            infoStatus.text = engine.status
            infoDevices.text = "${engine.peers.size + 1}"
            infoChannel.text = engine.channel
            for ((name, chip) in chipViews) {
                val selected = engine.channel.equals(name, true)
                chip.setTextColor(if (selected) Theme.bg else Theme.text)
                chip.background = shape(if (selected) Theme.accent else Theme.panelHi, 15)
            }
        }
    }
}

/** Four rising bars; `bars` of them are lit in the signal colour. */
private class SignalBars(context: Context) : View(context) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private var bars = 0
    private var color = Theme.sub

    fun set(bars: Int, color: Int) {
        if (bars == this.bars && color == this.color) return
        this.bars = bars
        this.color = color
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        val d = resources.displayMetrics.density
        val barW = 13 * d
        val gap = 5 * d
        for (i in 0 until 4) {
            val h = (16 + i * 11) * d
            val left = i * (barW + gap)
            paint.color = if (i < bars) color else Theme.panelHi
            canvas.drawRoundRect(RectF(left, height - h, left + barW, height.toFloat()), 3 * d, 3 * d, paint)
        }
    }
}

/** Big round talk button with a level ring, like the iOS app. */
private class TalkView(context: Context) : View(context) {
    var live = false
    var level = 0f
    var label = "HOLD TO TALK"
    var icon = "🎙"
    var onPress: () -> Unit = {}
    var onRelease: () -> Unit = {}
    private var pressed = false

    init { setLayerType(LAYER_TYPE_SOFTWARE, null) }

    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        typeface = Typeface.DEFAULT_BOLD
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                parent?.requestDisallowInterceptTouchEvent(true)
                if (!pressed) { pressed = true; onPress(); invalidate() }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                if (pressed) { pressed = false; onRelease(); invalidate() }
            }
        }
        return true
    }

    override fun onDraw(canvas: Canvas) {
        val d = resources.displayMetrics.density
        val cx = width / 2f
        val cy = height / 2f
        val s = minOf(width, height) / 1.22f   // ring diameter, like iOS `size`

        paint.style = Paint.Style.STROKE
        paint.strokeWidth = d
        paint.color = Theme.accent
        paint.alpha = if (live) 56 else 18
        canvas.drawCircle(cx, cy, s * 0.60f, paint)
        paint.alpha = 31
        canvas.drawCircle(cx, cy, s * 0.53f, paint)

        // Level ring
        val sweep = 360f * (if (live) maxOf(level, 0.18f) else 0.02f).coerceIn(0f, 1f)
        paint.alpha = 255
        paint.strokeWidth = 5 * d
        paint.strokeCap = Paint.Cap.ROUND
        canvas.drawArc(RectF(cx - s / 2, cy - s / 2, cx + s / 2, cy + s / 2), -90f, sweep, false, paint)

        // Button face
        val scale = if (pressed) 0.955f else 1f
        paint.style = Paint.Style.FILL
        paint.alpha = 255
        if (live) {
            paint.color = Theme.accent
            paint.setShadowLayer(34 * d, 0f, 0f, Color.argb(115, 255, 176, 33))
        } else {
            paint.clearShadowLayer()
            paint.color = Theme.panel
        }
        canvas.drawCircle(cx, cy, s * 0.40f * scale, paint)
        paint.clearShadowLayer()

        val fg = if (live) Theme.bg else Theme.text
        textPaint.color = fg
        textPaint.textSize = s * 0.13f
        canvas.drawText(icon, cx, cy - s * 0.01f, textPaint)
        textPaint.textSize = 12 * d
        textPaint.letterSpacing = 0.12f
        canvas.drawText(label, cx, cy + s * 0.12f, textPaint)
    }
}
