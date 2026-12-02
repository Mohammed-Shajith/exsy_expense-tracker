package com.shajith.exsy

/**
 * Decides what is allowed onto the phone's capture inbox at all. Everything
 * else - personal messages, chats, promos - is dropped here, before it is
 * stored anywhere, so exsy never keeps text that isn't about money from a
 * bank or a UPI app.
 */
object CaptureFilters {

    /** UPI and bank apps whose "money received" notifications are read. */
    val UPI_APPS = setOf(
        "com.google.android.apps.nbu.paisa.user", // Google Pay
        "com.phonepe.app", // PhonePe
        "net.one97.paytm", // Paytm
        "in.org.npci.upiapp", // BHIM
        "com.naviapp", // Navi
        "com.dreamplug.androidapp", // CRED
        "in.amazon.mShop.android.shopping", // Amazon Pay
        "com.mobikwik_new", // MobiKwik
        "com.freecharge.android", // Freecharge
        "money.super.payments", // super.money
        "com.nextbillion.groww", // Groww
        "com.myairtelapp", // Airtel Thanks
        "money.jupiter", // Jupiter
        "com.epifi.paisa", // Fi
        "com.sbi.upi", // BHIM SBI Pay
        "com.sbi.lotusintouch", // SBI YONO
        "com.csam.icici.bank.imobile", // ICICI iMobile
        "com.snapwork.hdfc", // HDFC Bank
        "com.enstage.wibmo.hdfc", // HDFC PayZapp
        "com.axis.mobile", // Axis Mobile
        "com.msf.kbank.mobile", // Kotak
    )

    /**
     * Apps that show bank SMS as notifications: the SMS apps themselves -
     * some phones (realme's Messages among them) show an alert without ever
     * storing it where other apps can read it - and Truecaller. Only
     * notifications from a bank's sender ID are kept; see [isBankSender].
     */
    val SMS_APPS = setOf(
        "com.android.mms", // realme / OPPO / OnePlus Messages
        "com.google.android.apps.messaging", // Google Messages
        "com.samsung.android.messaging", // Samsung Messages
        "com.miui.mms", // Xiaomi
        "com.android.messaging", // AOSP
        "com.truecaller",
    )

    // TRAI sender IDs: an operator prefix, a six-character header, and a
    // type suffix (-S service, -T transactional, -G government, -P promo).
    // Some phones drop the prefix. Uppercase only - a contact saved as
    // "Ravi" must never pass.
    private val SENDER_ID = Regex("""^(?:[A-Z]{2}-)?([A-Z0-9]{6})(?:-([STGP]))?$""")

    // Header fragments of banks' sender IDs, matching the app's bank list.
    private val BANK_HEADERS = listOf(
        "SBI", "HDFC", "ICICI", "AXIS", "KOTAK", "IDFC", "INDUS", "YESB", "PNB",
        "BOB", "BOI", "CANBNK", "UNION", "IOB", "FEDBNK", "AUBANK",
    )

    private val MENTIONS_RUPEES = Regex("""₹|\b(?:rs\.?|inr)\s*\d""", RegexOption.IGNORE_CASE)

    // Bank alerts often state the amount with no currency at all ("debited
    // by 130.00"), so a money verb counts too.
    private val MONEY_WORDS = Regex(
        """\b(?:debited|credited|debit|credit|spent|withdrawn|deposited|received|paid|sent|transferred)\b""",
        RegexOption.IGNORE_CASE,
    )

    /** A business sender ID that isn't promotional - any bank or company. */
    fun isBusinessSender(sender: String): Boolean {
        val match = SENDER_ID.matchEntire(sender.trim()) ?: return false
        return match.groupValues[2] != "P" && match.groupValues[1].any { it.isLetter() }
    }

    /** A non-promotional sender ID belonging to a known bank. */
    fun isBankSender(sender: String): Boolean {
        if (!isBusinessSender(sender)) return false
        val header = SENDER_ID.matchEntire(sender.trim())!!.groupValues[1]
        return BANK_HEADERS.any { header.contains(it) }
    }

    fun mentionsMoney(text: String) = MENTIONS_RUPEES.containsMatchIn(text) || MONEY_WORDS.containsMatchIn(text)

    /** Whether a notification from [packageName] titled [title] may be kept. */
    fun keepNotification(packageName: String, title: String, text: String): Boolean = when (packageName) {
        in UPI_APPS -> MENTIONS_RUPEES.containsMatchIn("$title $text")
        in SMS_APPS -> isBankSender(title) && mentionsMoney(text)
        else -> false
    }

    /** Whether an incoming SMS may be kept. */
    fun keepSms(sender: String, body: String) = isBusinessSender(sender) && mentionsMoney(body)
}
