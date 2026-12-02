package com.shajith.exsy

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Records payments made in GPay, which neither notifies about them nor
 * always gets a bank alert. The screens that say a payment is being made
 * or how it went - the PIN screen, the failure screen, the chat, history
 * and a payment's details - go on the capture inbox; GPay's success screen
 * is hidden from exsy, so what's kept of it, and of any other screen right
 * after a PIN screen, is only a marker saying which it was (see
 * [AfterPinWatcher]).
 *
 * Android only sends this service GPay's windows (see
 * res/xml/payment_screen_reader.xml); every other GPay screen is read and
 * dropped on the spot.
 */
class PaymentScreenReader : AccessibilityService() {

    companion object {
        const val GPAY = "com.google.android.apps.nbu.paisa.user"
        private const val SETTLE_MILLIS = 400L
        private const val TAG = "exsy.screen"
        private const val PREFS = "exsy_screen_reader"
        private const val LAST_PIN_AT = "last_pin_at"
    }

    private val handler = Handler(Looper.getMainLooper())
    private var readPending = false

    // Kept across restarts: realme can kill the reader mid-payment, and
    // Android brings it back seconds later, in time for the success screen.
    private val prefs by lazy { getSharedPreferences(PREFS, Context.MODE_PRIVATE) }
    private val afterPin by lazy { AfterPinWatcher(prefs.getLong(LAST_PIN_AT, 0L)) }

    // A screen fires many events while it draws, and an animated one - the
    // success tick - never stops: read at most every [SETTLE_MILLIS] for as
    // long as it changes, rather than waiting for it to settle.
    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        if (event.packageName?.toString() != GPAY || readPending) return
        readPending = true
        handler.postDelayed({
            readPending = false
            read()
        }, SETTLE_MILLIS)
    }

    override fun onInterrupt() {}

    override fun onServiceConnected() {
        super.onServiceConnected()
        Log.i(TAG, "reader connected")
        // A success screen may already be showing.
        handler.postDelayed({ read() }, SETTLE_MILLIS)
    }

    override fun onUnbind(intent: android.content.Intent?): Boolean {
        Log.i(TAG, "reader disconnected")
        return super.onUnbind(intent)
    }

    private var recheckPosted = false

    private fun read() {
        try {
            // A screen may sit in a window of its own over the payment.
            val roots = (windows.mapNotNull { it.root } + listOfNotNull(rootInActiveWindow))
                .filter { it.packageName?.toString() == GPAY }
                .distinct()
            if (roots.isEmpty()) return
            val now = System.currentTimeMillis()
            val screens = roots.map(::readWindow)
            watchAfterPin(screens, now)
            screens.forEach { keep(it, now) }
        } catch (e: Exception) {
            Log.w(TAG, "couldn't read the screen", e)
        }
    }

    /** One GPay window as read: its kind (null for anything else) and lines. */
    private class Screen(val kind: PaymentScreens.Kind?, val lines: List<String>, val children: Int)

    /**
     * Notes what GPay shows after a PIN screen, taking all its windows
     * together: the PIN screen if any window is it, else the first readable
     * one, else - every window blank - hidden. A hidden GPay is read again
     * a moment on, to see whether it stayed hidden.
     */
    private fun watchAfterPin(screens: List<Screen>, now: Long) {
        val pin = screens.any { it.kind == PaymentScreens.Kind.PIN }
        val readable = screens.firstOrNull { it.lines.isNotEmpty() }
        val sincePin = now - afterPin.lastPinAt
        val marker = when {
            pin -> afterPin.onScreen(PaymentScreens.Kind.PIN, blank = false, now = now)
            readable != null -> afterPin.onScreen(readable.kind, blank = false, now = now)
            else -> afterPin.onScreen(null, blank = true, now = now)
        }
        if (pin) prefs.edit().putLong(LAST_PIN_AT, now).apply()
        if (marker != null) {
            val added = CaptureInbox.get(this).addScreen(GPAY, marker.text, now, AfterPinWatcher.REPEAT_WINDOW_MILLIS)
            if (debuggable) {
                Log.d(TAG, "after PIN +${sincePin / 1000}s: $marker (${if (added) "kept" else "repeat"}), " +
                    "kind=${readable?.kind}, ${screens.sumOf { it.children }} children, ${screens.sumOf { it.lines.size }} lines")
            }
        } else if (debuggable && !pin && readable == null && afterPin.recheckAt() != null) {
            Log.d(TAG, "after PIN +${sincePin / 1000}s: hidden, checking it stays hidden")
        }
        val recheckAt = afterPin.recheckAt() ?: return
        if (recheckPosted) return
        recheckPosted = true
        handler.postDelayed({
            recheckPosted = false
            read()
        }, (recheckAt - now).coerceAtLeast(0) + 100)
    }

    private val debuggable by lazy { applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0 }

    private fun readWindow(root: AccessibilityNodeInfo): Screen {
        val lines = mutableListOf<String>()
        collect(root, lines, 0)
        PaymentScreens.joinSplitAmounts(lines)
        return Screen(PaymentScreens.kind(lines), lines, root.childCount)
    }

    /** Puts a payment screen on the capture inbox - what of it is kept. */
    private fun keep(screen: Screen, now: Long) {
        val kind = screen.kind
        if (kind == null) {
            // While the reader is new: how GPay's other money screens read,
            // to the phone's own log, in development builds only.
            if (debuggable && screen.lines.any { it.contains('₹') }) {
                Log.d(TAG, "other screen: ${screen.lines.take(30).joinToString(" | ")}")
            }
            return
        }
        val kept = PaymentScreens.keep(kind, screen.lines).joinToString("\n")
        val inbox = CaptureInbox.get(this)
        val added = when (kind) {
            // One payment's PIN screen, however often it redraws, is one
            // item; a new PIN screen - another payment, even to the same
            // person for the same amount - is another.
            PaymentScreens.Kind.PIN -> inbox.addScreen(GPAY, kept, now, identityTime = afterPin.pinSessionStart)
            PaymentScreens.Kind.FAILED -> inbox.addScreen(GPAY, kept, now, PaymentScreens.REPEAT_WINDOW_MILLIS)
            else -> inbox.addScreen(GPAY, kept, now)
        }
        if (added && debuggable) Log.d(TAG, "kept $kind: ${kept.replace("\n", " | ")}")
    }

    private fun collect(node: AccessibilityNodeInfo, out: MutableList<String>, depth: Int) {
        if (depth > 40 || out.size > 120) return
        val text = node.text?.toString()?.trim()
        val description = node.contentDescription?.toString()?.trim()
        for (value in listOfNotNull(text, description.takeIf { it != text })) {
            // Flutter apps like GPay may merge a group's labels into one,
            // newline-separated.
            value.split('\n').map { it.trim() }.filter { it.isNotEmpty() }.forEach(out::add)
        }
        for (i in 0 until node.childCount) node.getChild(i)?.let { collect(it, out, depth + 1) }
    }
}

/**
 * Says how a payment went from what GPay shows after its PIN screen. GPay
 * hides its success screen from accessibility services (Android 15's
 * "sensitive" screens), so it reads blank - but GPay also goes blank for a
 * moment when the user backs out of the PIN screen (1.7 s, testing 06 on
 * 1 Nov 2026), while its success screen stays hidden as the tick plays and
 * the receipt shows (15 s, testing 05). So only a GPay that stays hidden
 * for [HIDDEN_FOR_MILLIS] is [Marker.HIDDEN]. Its failure screen is
 * readable and handled as such. Any other screen is [Marker.OTHER] - the
 * user went back, or a step on the way to the success screen; the app
 * decides which from what follows.
 *
 * Only screens within [WATCH_MILLIS] of the last PIN screen count, and a
 * marker holds nothing of the screen itself. Call [onScreen] once per read
 * of GPay, with all its windows taken together.
 */
class AfterPinWatcher(lastPinAt: Long = 0L) {
    enum class Marker(val text: String) {
        HIDDEN("exsy:after-pin:hidden"),
        OTHER("exsy:after-pin:other"),
    }

    companion object {
        const val WATCH_MILLIS = 2L * 60 * 1000

        /** The same marker within this is kept once. */
        const val REPEAT_WINDOW_MILLIS = 30L * 1000

        /** How long GPay must stay hidden after a PIN screen to be its success screen. */
        const val HIDDEN_FOR_MILLIS = 3_000L
    }

    var lastPinAt = lastPinAt
        private set

    /** When the PIN screen showing now (or last) first appeared. */
    var pinSessionStart = lastPinAt
        private set

    private var onPinScreen = false
    private var hiddenSince: Long? = null
    private var hiddenMarked = false

    /** When GPay, hidden now, should be read again to see if it still is; null when nothing waits. */
    fun recheckAt(): Long? = hiddenSince?.takeIf { !hiddenMarked }?.plus(HIDDEN_FOR_MILLIS)

    fun onScreen(kind: PaymentScreens.Kind?, blank: Boolean, now: Long): Marker? {
        if (kind == PaymentScreens.Kind.PIN) {
            if (!onPinScreen) pinSessionStart = now
            onPinScreen = true
            lastPinAt = now
            hiddenSince = null
            hiddenMarked = false
            return null
        }
        onPinScreen = false
        if (lastPinAt == 0L || now < lastPinAt || now - lastPinAt > WATCH_MILLIS) {
            hiddenSince = null
            return null
        }
        if (blank) {
            val since = hiddenSince ?: now.also { hiddenSince = it }
            if (!hiddenMarked && now - since >= HIDDEN_FOR_MILLIS) {
                hiddenMarked = true
                return Marker.HIDDEN
            }
            return null
        }
        hiddenSince = null
        return when (kind) {
            PaymentScreens.Kind.FAILED -> null
            // A readable success screen (older Android) is recorded as itself.
            PaymentScreens.Kind.RECEIPT -> null
            else -> Marker.OTHER
        }
    }
}

/**
 * The GPay screens that matter, and what of each is kept. GPay hides its
 * receipt from accessibility services (Android 15's "sensitive" screens),
 * so a payment is seen starting on the PIN screen - which shows the
 * amount, the payee and the paying bank, never the PIN - and confirmed by
 * the "Paid" line in the chat with that person.
 */
object PaymentScreens {
    enum class Kind { RECEIPT, PIN, FAILED, CHAT, DETAILS, HISTORY }

    /** The same PIN or failure screen read again within this is the same one. */
    const val REPEAT_WINDOW_MILLIS = 5L * 60 * 1000

    private val PAID_TO = Regex("""^paid to\b""", RegexOption.IGNORE_CASE)
    private val AMOUNT = Regex("""₹\s*\d""")
    private val ENTER_PIN = Regex("""\benter (?:your )?(?:upi )?pin\b""", RegexOption.IGNORE_CASE)
    private val PAY_AMOUNT = Regex("""^pay\s*₹\s*\d""", RegexOption.IGNORE_CASE)
    private val NOT_DEBITED = Regex("""not been debited|payment (?:has )?(?:failed|declined)""", RegexOption.IGNORE_CASE)
    private val BUBBLE_START = Regex("""^payment to\b""", RegexOption.IGNORE_CASE)
    private val BUBBLE_STATUS = Regex("""^(?:paid|failed|declined|pending|processing)\s*•""", RegexOption.IGNORE_CASE)
    private val BUBBLE_AMOUNT = Regex("""^₹\s*[\d,]+(?:\.\d{1,2})?$""")
    private val KEYPAD = Regex("""^\d$""")

    // A payment's details: "Completed", "25 Oct 2026, 9:56 pm", "To Bigsave
    // Supermarket", "₹106", "State Bank of India ending with 2 1 5 0",
    // "UPI transaction ID", "2 5 0 4 1 2 8 7 1 6 4 2".
    private val STATUS = Regex("""^(?:completed|pending|processing|refunded|failed)$""", RegexOption.IGNORE_CASE)
    private val DATE_TIME = Regex(
        """^\d{1,2}\s+[a-z]{3,9}\s+\d{4}(?:,|\s+at)\s+\d{1,2}:\d{2}\s*[ap]\.?\s*m$""",
        RegexOption.IGNORE_CASE,
    )
    private val PLAIN_AMOUNT = Regex("""^₹\s*[\d,]+(?:\.\d{1,2})?$""")
    private val AMOUNT_MOVED = Regex(
        """^₹\s*[\d,]+(?:\.\d{1,2})?\s+(?:was debited|was credited|paid|received.*|sent to .+|credited.*)$""",
        RegexOption.IGNORE_CASE,
    )
    private val TO_OR_FROM = Regex("""^(?:to|from)\s+[^:].*$""", RegexOption.IGNORE_CASE)
    private val ACCOUNT = Regex("""ending with""", RegexOption.IGNORE_CASE)
    private val UPI_ID_LABEL = Regex("""^upi transaction id$""", RegexOption.IGNORE_CASE)
    private val SPACED_DIGITS = Regex("""^[\d ]{10,}$""")

    // The history list: "Bigsave Supermarket", "₹106 debited", "25 October",
    // under "2026", "October" headings; a failed one shows "₹10" then "Failed".
    private val HISTORY_AMOUNT = Regex("""^₹\s*[\d,]+(?:\.\d{1,2})?\s+(?:debited|credited)$""", RegexOption.IGNORE_CASE)
    private val MONTHS = """(?:january|february|march|april|may|june|july|august|september|october|november|december)"""
    private val DAY_MONTH = Regex("""^\d{1,2}\s+$MONTHS$""", RegexOption.IGNORE_CASE)
    private val MONTH = Regex("""^$MONTHS$""", RegexOption.IGNORE_CASE)
    private val YEAR = Regex("""^20\d{2}$""")

    fun kind(lines: List<String>): Kind? = when {
        lines.any { PAID_TO.containsMatchIn(it) } && lines.any { AMOUNT.containsMatchIn(it) } -> Kind.RECEIPT
        lines.any { ENTER_PIN.containsMatchIn(it) } && lines.any { PAY_AMOUNT.containsMatchIn(it) } -> Kind.PIN
        lines.any { NOT_DEBITED.containsMatchIn(it) } && lines.any { AMOUNT.containsMatchIn(it) } -> Kind.FAILED
        lines.any { BUBBLE_START.containsMatchIn(it) } && lines.any { BUBBLE_STATUS.containsMatchIn(it) } -> Kind.CHAT
        lines.any { STATUS.matches(it) } && lines.any { DATE_TIME.matches(it) } &&
            lines.any { PLAIN_AMOUNT.matches(it) || AMOUNT_MOVED.matches(it) } -> Kind.DETAILS
        lines.any { HISTORY_AMOUNT.matches(it) } -> Kind.HISTORY
        else -> null
    }

    fun isSuccess(lines: List<String>) = kind(lines) == Kind.RECEIPT

    /** Drops what isn't needed: the PIN pad, and everything in a chat but its payments. */
    fun keep(kind: Kind, lines: List<String>): List<String> = when (kind) {
        Kind.RECEIPT, Kind.FAILED -> lines
        Kind.PIN -> lines.filterNot { KEYPAD.matches(it) }
        Kind.CHAT -> lines.filter { BUBBLE_START.containsMatchIn(it) || BUBBLE_STATUS.containsMatchIn(it) || BUBBLE_AMOUNT.matches(it) }
        Kind.DETAILS -> lines.filterIndexed { i, line ->
            STATUS.matches(line) || DATE_TIME.matches(line) || PLAIN_AMOUNT.matches(line) || AMOUNT_MOVED.matches(line) ||
                TO_OR_FROM.matches(line) || ACCOUNT.containsMatchIn(line) || UPI_ID_LABEL.matches(line) ||
                (i > 0 && UPI_ID_LABEL.matches(lines[i - 1]) && SPACED_DIGITS.matches(line))
        }
        // Each entry's name is the line just above its amount.
        Kind.HISTORY -> lines.filterIndexed { i, line ->
            val isAmount = HISTORY_AMOUNT.matches(line) || PLAIN_AMOUNT.matches(line)
            val namesAnAmount = i + 1 < lines.size && (HISTORY_AMOUNT.matches(lines[i + 1]) || PLAIN_AMOUNT.matches(lines[i + 1]))
            isAmount || namesAnAmount || DAY_MONTH.matches(line) || MONTH.matches(line) || YEAR.matches(line) || STATUS.matches(line)
        }
    }

    /** "₹" and "2" drawn as separate labels become one line, "₹2". */
    fun joinSplitAmounts(lines: MutableList<String>) {
        var i = 0
        while (i < lines.size - 1) {
            if (lines[i] == "₹" && lines[i + 1].firstOrNull()?.isDigit() == true) {
                lines[i] = "₹" + lines.removeAt(i + 1)
            }
            i++
        }
    }
}
