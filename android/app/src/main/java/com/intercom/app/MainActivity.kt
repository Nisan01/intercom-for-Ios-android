package com.intercom.app

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.Switch
import android.widget.TextView

class MainActivity : Activity() {

    private lateinit var engine: IntercomEngine
    private lateinit var statusView: TextView
    private lateinit var peersView: TextView
    private lateinit var talkButton: Button
    private lateinit var channelInput: EditText
    private lateinit var nameInput: EditText

    private val bg = Color.parseColor("#0E1116")
    private val panel = Color.parseColor("#1A1F27")
    private val accent = Color.parseColor("#FF9F1C")
    private val live = Color.parseColor("#3DDC84")

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        engine = IntercomEngine(this) { refresh() }
        setContentView(buildUi())

        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
            engine.start()
        } else {
            requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 1)
        }
    }

    override fun onRequestPermissionsResult(code: Int, perms: Array<out String>, results: IntArray) {
        if (results.isNotEmpty() && results[0] == PackageManager.PERMISSION_GRANTED) {
            engine.start()
        } else {
            statusView.text = "Microphone permission is required"
        }
    }

    override fun onDestroy() {
        engine.stop()
        super.onDestroy()
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun round(color: Int, radius: Int = 14) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
    }

    private fun label(text: String, size: Float, color: Int = Color.WHITE, bold: Boolean = false) =
        TextView(this).apply {
            this.text = text
            textSize = size
            setTextColor(color)
            if (bold) setTypeface(typeface, Typeface.BOLD)
        }

    private fun field(hint: String, value: String) = EditText(this).apply {
        setText(value)
        this.hint = hint
        setTextColor(Color.WHITE)
        setHintTextColor(Color.GRAY)
        setSingleLine()
        imeOptions = EditorInfo.IME_ACTION_DONE
        background = round(panel, 10)
        setPadding(dp(12), dp(10), dp(12), dp(10))
    }

    private fun buildUi(): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(bg)
            setPadding(dp(16), dp(32), dp(16), dp(16))
        }

        root.addView(label("INTERCOM", 22f, accent, true))
        statusView = label("Starting…", 14f, Color.LTGRAY)
        root.addView(statusView)

        nameInput = field("Your name", engine.name)
        root.addView(nameInput, lp(top = 16))
        nameInput.setOnEditorActionListener { v, _, _ -> engine.changeName(v.text.toString()); true }
        nameInput.setOnFocusChangeListener { v, focused ->
            if (!focused) engine.changeName((v as EditText).text.toString())
        }

        val channelRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        channelInput = field("Channel", engine.channel)
        channelRow.addView(channelInput, LinearLayout.LayoutParams(0, -2, 1f))
        val join = Button(this).apply {
            text = "Join"
            setOnClickListener {
                engine.applyChannel(channelInput.text.toString())
                channelInput.clearFocus()
            }
        }
        channelRow.addView(join)
        root.addView(channelRow, lp(top = 8))

        val auto = Switch(this).apply {
            text = "Follow room channel"
            setTextColor(Color.WHITE)
            isChecked = engine.autoChannel
            setOnCheckedChangeListener { _, on -> engine.changeAutoChannel(on) }
        }
        root.addView(auto, lp(top = 8))

        val open = Switch(this).apply {
            text = "Open mic"
            setTextColor(Color.WHITE)
            setOnCheckedChangeListener { _, on -> engine.changeOpenMic(on) }
        }
        root.addView(open, lp(top = 4))

        peersView = label("", 14f, Color.WHITE)
        root.addView(peersView, lp(top = 12))

        val spacer = View(this)
        root.addView(spacer, LinearLayout.LayoutParams(0, 0, 1f))

        talkButton = Button(this).apply {
            text = "HOLD TO TALK"
            setTextColor(Color.WHITE)
            textSize = 16f
            setTypeface(typeface, Typeface.BOLD)
            background = round(panel, 120)
            setOnTouchListener { v, event ->
                when (event.actionMasked) {
                    MotionEvent.ACTION_DOWN -> { v.parent.requestDisallowInterceptTouchEvent(true); engine.beginTransmit() }
                    MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> engine.endTransmit()
                }
                true
            }
        }
        root.addView(talkButton, LinearLayout.LayoutParams(dp(220), dp(220)).apply {
            gravity = Gravity.CENTER_HORIZONTAL
            bottomMargin = dp(16)
        })
        return root
    }

    private fun lp(top: Int) = LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(top) }

    private fun refresh() {
        statusView.text = engine.status
        if (!channelInput.hasFocus() && channelInput.text.toString() != engine.channel) {
            channelInput.setText(engine.channel)
        }

        val now = android.os.SystemClock.elapsedRealtime()
        val list = engine.peers
        peersView.text = if (list.isEmpty()) "No one else here yet" else
            list.joinToString("\n") { p ->
                val talking = if (p.talkingUntil > now) "  🎙 talking" else ""
                val ch = if (p.channel.equals(engine.channel, true)) "" else "  [${p.channel}]"
                "• ${p.name}$ch$talking"
            }

        val active = if (engine.openMic) true else engine.transmitting
        talkButton.background = round(if (active) live else panel, 120)
        talkButton.setTextColor(if (active) bg else Color.WHITE)
        talkButton.text = when {
            engine.openMic -> "LIVE"
            engine.transmitting -> "TALKING"
            else -> "HOLD TO TALK"
        }
    }
}
