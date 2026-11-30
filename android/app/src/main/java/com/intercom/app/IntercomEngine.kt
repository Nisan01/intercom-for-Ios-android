package com.intercom.app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import org.json.JSONObject
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.NetworkInterface
import java.nio.ByteBuffer
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue

/**
 * Android side of the intercom. Speaks the same UDP-broadcast protocol as the iOS
 * app's LanTransport:
 *
 *   0xA1, type, nameLen, name(utf8), body
 *   type 0x03 audio   : hash(2 LE), seq(2 LE), PCM16 16 kHz mono (20 ms = 640 bytes)
 *   type 0x04 control : JSON  {"t":"channel","c":..,"s":..} / {"t":"ptt","on":..}
 */
class IntercomEngine(private val context: Context, private val onChange: () -> Unit) {

    data class Peer(
        val name: String,
        var channel: String,
        var since: Double,
        var lastSeen: Long,
        var talkingUntil: Long = 0,
        @Volatile var addr: InetAddress? = null
    )

    companion object {
        const val PORT = 47474
        const val SAMPLE_RATE = 16000
        const val FRAME_SAMPLES = 320
        private const val TYPE_AUDIO: Byte = 0x03
        private const val TYPE_CONTROL: Byte = 0x04

        val CHANNELS = listOf(
            "Alpha", "Bravo", "Charlie", "Delta", "Echo", "Foxtrot", "Golf", "Hotel",
            "India", "Juliet", "Kilo", "Lima", "Mike", "November", "Oscar", "Papa",
            "Quebec", "Romeo", "Sierra", "Tango", "Uniform", "Victor", "Whiskey",
            "X-Ray", "Yankee", "Zulu"
        )

        /** FNV-1a over the lower-cased channel name, folded to 16 bits (matches iOS). */
        fun channelHash(channel: String): Int {
            var h = 2166136261L.toInt()
            for (b in channel.lowercase(Locale.ROOT).toByteArray(Charsets.UTF_8)) {
                h = h xor (b.toInt() and 0xFF)
                h *= 16777619
            }
            return (h xor (h ushr 16)) and 0xFFFF
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private val prefs = context.getSharedPreferences("intercom", Context.MODE_PRIVATE)
    private val sender = Executors.newSingleThreadExecutor()
    private val peerMap = ConcurrentHashMap<String, Peer>()
    private val startedAt = (System.currentTimeMillis() / 1000).toDouble()

    @Volatile var name: String = prefs.getString("name", null) ?: (Build.MODEL ?: "Android")
        private set
    @Volatile var channel: String =
        prefs.getString("channel", null) ?: CHANNELS.random()
        private set
    @Volatile var autoChannel: Boolean = prefs.getBoolean("auto", true)
        private set
    @Volatile var openMic: Boolean = false
    @Volatile var transmitting: Boolean = false
        private set
    @Volatile var status: String = "Starting…"
        private set
    @Volatile var level: Float = 0f
        private set

    private var hash = channelHash(channel)
    @Volatile private var running = false
    private var socket: DatagramSocket? = null
    private var record: AudioRecord? = null
    private var track: AudioTrack? = null
    private var multicastLock: WifiManager.MulticastLock? = null
    private var previousAudioMode = AudioManager.MODE_NORMAL
    private val playQueue = LinkedBlockingQueue<ByteArray>()
    private var seq = 0

    val peers: List<Peer>
        get() = peerMap.values.sortedBy { it.name.lowercase(Locale.ROOT) }

    // ---- lifecycle -------------------------------------------------------------

    fun start() {
        if (running) return
        running = true

        val wifi = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        multicastLock = wifi.createMulticastLock("intercom").apply {
            setReferenceCounted(false)
            acquire()
        }

        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        previousAudioMode = audio.mode
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
        @Suppress("DEPRECATION")
        run { audio.isSpeakerphoneOn = true }

        openSocket()
        startPlayback()
        startCapture()
        Thread(::receiveLoop, "intercom-rx").start()
        Thread(::tickLoop, "intercom-tick").start()
    }

    fun stop() {
        running = false
        transmitting = false
        try { socket?.close() } catch (_: Exception) {}
        try { record?.stop(); record?.release() } catch (_: Exception) {}
        try { track?.stop(); track?.release() } catch (_: Exception) {}
        record = null
        track = null
        playQueue.clear()
        multicastLock?.let { if (it.isHeld) it.release() }
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audio.mode = previousAudioMode
        @Suppress("DEPRECATION")
        run { audio.isSpeakerphoneOn = false }
    }

    // ---- user actions ----------------------------------------------------------

    fun changeName(raw: String) {
        val value = raw.trim().ifEmpty { Build.MODEL ?: "Android" }.take(40)
        if (value == name) return
        name = value
        prefs.edit().putString("name", value).apply()
        sendHello()
    }

    fun applyChannel(raw: String, userInitiated: Boolean = true) {
        val value = raw.trim().ifEmpty { "General" }.take(24)
        if (userInitiated && autoChannel) {
            autoChannel = false
            prefs.edit().putBoolean("auto", false).apply()
        }
        if (value.equals(channel, ignoreCase = true)) { notifyChange(); return }
        channel = value
        hash = channelHash(value)
        prefs.edit().putString("channel", value).apply()
        sendHello()
        notifyChange()
    }

    fun changeAutoChannel(on: Boolean) {
        autoChannel = on
        prefs.edit().putBoolean("auto", on).apply()
        if (on) adoptChannelIfNeeded()
        notifyChange()
    }

    fun beginTransmit() {
        if (openMic) return
        transmitting = true
        sendControl(JSONObject().put("t", "ptt").put("on", true))
        notifyChange()
    }

    fun endTransmit() {
        if (openMic) return
        transmitting = false
        sendControl(JSONObject().put("t", "ptt").put("on", false))
        level = 0f
        notifyChange()
    }

    fun changeOpenMic(on: Boolean) {
        openMic = on
        transmitting = false
        notifyChange()
    }

    // ---- network ---------------------------------------------------------------

    private fun openSocket() {
        try {
            val s = DatagramSocket(null)
            s.reuseAddress = true
            s.broadcast = true
            s.bind(java.net.InetSocketAddress(PORT))
            socket = s
        } catch (e: Exception) {
            status = "Network error: ${e.message}"
        }
    }

    private fun broadcastTargets(): List<InetAddress> {
        val out = LinkedHashSet<InetAddress>()
        try {
            for (ni in NetworkInterface.getNetworkInterfaces()) {
                if (!ni.isUp || ni.isLoopback) continue
                for (ia in ni.interfaceAddresses) {
                    val b = ia.broadcast
                    if (b is Inet4Address) out.add(b)
                }
            }
        } catch (_: Exception) {}
        if (out.isEmpty()) out.add(InetAddress.getByName("255.255.255.255"))
        return out.toList()
    }

    @Volatile private var targets: List<InetAddress> = emptyList()

    private fun packet(type: Byte, body: ByteArray): ByteArray {
        val nameBytes = name.toByteArray(Charsets.UTF_8).let { if (it.size > 60) it.copyOf(60) else it }
        val buf = ByteBuffer.allocate(3 + nameBytes.size + body.size)
        buf.put(0xA1.toByte()).put(type).put(nameBytes.size.toByte()).put(nameBytes).put(body)
        return buf.array()
    }

    /**
     * Audio and control go unicast to every peer we have heard from (Wi-Fi broadcast
     * frames are slow and unacknowledged, which made audio choppy). Hellos also
     * broadcast so peers we have not heard yet can discover us.
     */
    private fun send(data: ByteArray, discover: Boolean = false) {
        sender.execute {
            val s = socket ?: return@execute
            val dests = LinkedHashSet<InetAddress>()
            for (p in peerMap.values) p.addr?.let { dests.add(it) }
            if (discover || dests.isEmpty()) dests.addAll(targets)
            for (addr in dests) {
                try { s.send(DatagramPacket(data, data.size, addr, PORT)) } catch (_: Exception) {}
            }
        }
    }

    private fun sendControl(obj: JSONObject, discover: Boolean = false) =
        send(packet(TYPE_CONTROL, obj.toString().toByteArray()), discover)

    private fun sendHello() {
        sendControl(JSONObject().put("t", "channel").put("c", channel).put("s", startedAt), true)
    }

    private fun receiveLoop() {
        val buf = ByteArray(2048)
        while (running) {
            val s = socket ?: break
            try {
                val dp = DatagramPacket(buf, buf.size)
                s.receive(dp)
                handle(buf.copyOf(dp.length), dp.address)
            } catch (_: Exception) {
                if (!running) break
            }
        }
    }

    private fun handle(b: ByteArray, packetSource: InetAddress?) {
        if (b.size < 4 || b[0] != 0xA1.toByte()) return
        val nameLen = b[2].toInt() and 0xFF
        val bodyStart = 3 + nameLen
        if (b.size < bodyStart) return
        val from = String(b, 3, nameLen, Charsets.UTF_8)
        if (from.isEmpty() || from == name) return

        val now = SystemClock.elapsedRealtime()
        val peer = peerMap.getOrPut(from) { Peer(from, channel, Double.MAX_VALUE, now) }
        peer.lastSeen = now
        peer.addr = packetSource

        when (b[1]) {
            TYPE_AUDIO -> {
                if (b.size <= bodyStart + 4) return
                val h = (b[bodyStart].toInt() and 0xFF) or ((b[bodyStart + 1].toInt() and 0xFF) shl 8)
                if (h != hash) return
                peer.talkingUntil = now + 700
                if (playQueue.size < 15) {
                    playQueue.offer(b.copyOfRange(bodyStart + 4, b.size))
                }
            }
            TYPE_CONTROL -> {
                val json = try { JSONObject(String(b, bodyStart, b.size - bodyStart, Charsets.UTF_8)) }
                catch (_: Exception) { return }
                when (json.optString("t")) {
                    "ptt" -> if (json.optBoolean("on")) peer.talkingUntil = now + 700
                    "mute" -> if (!json.optBoolean("on")) peer.talkingUntil = now + 700
                    "channel" -> {
                        peer.channel = json.optString("c", peer.channel)
                        peer.since = json.optDouble("s", Double.MAX_VALUE)
                        main.post { adoptChannelIfNeeded() }
                    }
                }
            }
        }
    }

    /** The oldest device owns the channel; newer devices follow it. */
    private fun adoptChannelIfNeeded() {
        if (!autoChannel) return
        var bestName = name
        var bestSince = startedAt
        var bestChannel = channel
        for (p in peerMap.values) {
            if (p.channel.isEmpty()) continue
            val earlier = p.since < bestSince ||
                (p.since == bestSince && p.name.lowercase(Locale.ROOT) < bestName.lowercase(Locale.ROOT))
            if (earlier) { bestName = p.name; bestSince = p.since; bestChannel = p.channel }
        }
        if (bestName.equals(name, ignoreCase = true)) return
        if (bestChannel.equals(channel, ignoreCase = true)) return
        applyChannel(bestChannel, userInitiated = false)
    }

    private fun tickLoop() {
        var n = 0
        while (running) {
            if (n % 4 == 0) {
                targets = broadcastTargets()
                sendHello()
                val now = SystemClock.elapsedRealtime()
                peerMap.values.removeIf { now - it.lastSeen > 5000 }
            }
            n++
            val count = peerMap.size
            status = if (count == 0) "Searching for devices…" else "${count + 1} devices · channel $channel"
            if (!transmitting && !openMic) level = 0f
            notifyChange()
            try { Thread.sleep(250) } catch (_: InterruptedException) { return }
        }
    }

    private fun notifyChange() { main.post(onChange) }

    // ---- audio -----------------------------------------------------------------

    private fun startPlayback() {
        val min = AudioTrack.getMinBufferSize(
            SAMPLE_RATE, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT
        )
        val t = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setSampleRate(SAMPLE_RATE)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setBufferSizeInBytes(maxOf(min, 6400))
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()
        t.play()
        track = t
        Thread({
            while (running) {
                try {
                    val frame = playQueue.take()
                    t.write(frame, 0, frame.size)
                } catch (_: InterruptedException) {
                    return@Thread
                } catch (_: Exception) {
                    return@Thread
                }
            }
        }, "intercom-play").start()
    }

    private fun startCapture() {
        val min = AudioRecord.getMinBufferSize(
            SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT
        )
        val r = try {
            AudioRecord(
                MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                maxOf(min, FRAME_SAMPLES * 2 * 4)
            )
        } catch (e: Exception) {
            status = "Mic error: ${e.message}"
            return
        }
        if (r.state != AudioRecord.STATE_INITIALIZED) {
            status = "Mic unavailable (permission?)"
            return
        }
        r.startRecording()
        record = r

        Thread({
            val shorts = ShortArray(FRAME_SAMPLES)
            while (running) {
                var read = 0
                while (read < FRAME_SAMPLES && running) {
                    val n = r.read(shorts, read, FRAME_SAMPLES - read)
                    if (n <= 0) break
                    read += n
                }
                if (read < FRAME_SAMPLES) continue
                if (!(transmitting || openMic)) continue

                val bytes = ByteBuffer.allocate(FRAME_SAMPLES * 2).order(java.nio.ByteOrder.LITTLE_ENDIAN)
                var peak = 0
                for (s in shorts) {
                    bytes.putShort(s)
                    val a = kotlin.math.abs(s.toInt())
                    if (a > peak) peak = a
                }
                level = minOf(1f, peak / 12000f)

                val body = ByteBuffer.allocate(4 + FRAME_SAMPLES * 2)
                body.put((hash and 0xFF).toByte()).put(((hash shr 8) and 0xFF).toByte())
                body.put((seq and 0xFF).toByte()).put(((seq shr 8) and 0xFF).toByte())
                body.put(bytes.array())
                seq = (seq + 1) and 0xFFFF
                send(packet(TYPE_AUDIO, body.array()))
            }
        }, "intercom-capture").start()
    }
}
