"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.companyDriverLogin = exports.resetDiditVerification = exports.syncDiditVerification = exports.createDiditSession = exports.diditWebhook = exports.paystackWebhook = exports.chargeMobileMoney = exports.submitMoMoOtp = exports.submitPaystackOtp = exports.chargeWithAuthorization = exports.verifyPaystackPayment = exports.initializePayment = void 0;
const https_1 = require("firebase-functions/v2/https");
const v2_1 = require("firebase-functions/v2");
const logger = require("firebase-functions/logger");
const crypto = require("crypto");
(0, v2_1.setGlobalOptions)({ maxInstances: 10 });
let adminModule = null;
let defaultApp = null;
function getAdmin() {
    if (!adminModule) {
        // Lazy-load firebase-admin so Firebase CLI discovery completes fast without hitting the 10s timeout
        adminModule = require("firebase-admin");
    }
    if (!defaultApp) {
        try {
            defaultApp = adminModule.app();
        }
        catch {
            defaultApp = adminModule.initializeApp();
        }
    }
    return {
        db: adminModule.firestore(defaultApp),
        auth: adminModule.auth(defaultApp),
        messaging: adminModule.messaging(defaultApp),
        FieldValue: adminModule.firestore.FieldValue,
    };
}
const SETTINGS_DOC_PATH = "Settings/GLOBAL_SETTINGS";
const DEFAULT_DIDIT_KYC_URL = "https://verify.didit.me/u/feF_OTZ5Qum4aKXGsawKIw";
const DEFAULT_DIDIT_KYB_URL = "https://verify.didit.me/u/J3SsDesfQUaE2Ufnr8-azQ";
const DEFAULT_DIDIT_KYC_WORKFLOW_ID = "7de17f39-3679-42e9-b868-a5c6b1ac0a23";
const DEFAULT_DIDIT_KYB_WORKFLOW_ID = "2774ac0d-eb1f-4146-84d9-47e7afcf9acd";
// ================= SECURITY HELPERS =================
function requireAuth(request) {
    const uid = request?.auth?.uid;
    if (!uid || typeof uid !== "string" || !uid.trim()) {
        throw new https_1.HttpsError("unauthenticated", "Authentication is required to perform this action.");
    }
    return uid.trim();
}
function validatePositiveAmount(rawAmount) {
    const amount = Number(rawAmount);
    if (!Number.isFinite(amount) || amount <= 0 || amount > 1000000) {
        throw new https_1.HttpsError("invalid-argument", "Invalid payment amount.");
    }
    return amount;
}
function hashIdentityValue(namespace, rawValue) {
    const normalized = rawValue.trim().toUpperCase().replace(/[^A-Z0-9]/g, "");
    return crypto
        .createHash("sha256")
        .update(`haujzo_id_v1:${namespace}:${normalized}`, "utf8")
        .digest("hex");
}
function createScryptPinHash(pin) {
    const salt = crypto.randomBytes(16).toString("hex");
    const derived = crypto.scryptSync(pin, salt, 32).toString("hex");
    return `scrypt:${salt}:${derived}`;
}
function verifyStoredPin(inputPin, storedHash, storedPlaintext) {
    const normalizedInput = inputPin.trim();
    if (!normalizedInput)
        return { valid: false, needsUpgrade: false };
    if (storedHash && storedHash.startsWith("scrypt:")) {
        const parts = storedHash.split(":");
        if (parts.length === 3) {
            const salt = parts[1];
            const expectedHex = parts[2];
            const derivedHex = crypto.scryptSync(normalizedInput, salt, 32).toString("hex");
            const a = Buffer.from(derivedHex, "hex");
            const b = Buffer.from(expectedHex, "hex");
            if (a.length === b.length && crypto.timingSafeEqual(a, b)) {
                return { valid: true, needsUpgrade: false };
            }
            return { valid: false, needsUpgrade: false };
        }
    }
    if (storedPlaintext) {
        const a = Buffer.from(normalizedInput, "utf8");
        const b = Buffer.from(storedPlaintext.trim(), "utf8");
        if (a.length === b.length && crypto.timingSafeEqual(a, b)) {
            return { valid: true, needsUpgrade: true };
        }
    }
    return { valid: false, needsUpgrade: false };
}
async function getDiditApiConfig() {
    const { db } = getAdmin();
    let apiKey = (process.env.DIDIT_API_KEY || "").trim();
    let kycUrl = DEFAULT_DIDIT_KYC_URL;
    let kybUrl = DEFAULT_DIDIT_KYB_URL;
    let kycWorkflowId = DEFAULT_DIDIT_KYC_WORKFLOW_ID;
    let kybWorkflowId = DEFAULT_DIDIT_KYB_WORKFLOW_ID;
    const candidatePaths = [
        "Settings/didit_settings",
        "app_settings/didit_settings",
        SETTINGS_DOC_PATH,
    ];
    for (const path of candidatePaths) {
        try {
            const snap = await db.doc(path).get();
            if (!snap.exists)
                continue;
            const data = snap.data() || {};
            const rawApiKey = data.diditApiKey || data.apiKey || data.api_key || "";
            if (!apiKey && rawApiKey && String(rawApiKey).trim() && String(rawApiKey).trim() !== "YOUR_DIDIT_API_KEY") {
                apiKey = String(rawApiKey).trim();
            }
            const rawKycUrl = data.diditKycUrl || data.kycUrl || data.kyc_url || "";
            if (rawKycUrl && String(rawKycUrl).trim()) {
                kycUrl = String(rawKycUrl).trim();
            }
            const rawKybUrl = data.diditKybUrl || data.kybUrl || data.kyb_url || "";
            if (rawKybUrl && String(rawKybUrl).trim()) {
                kybUrl = String(rawKybUrl).trim();
            }
            const rawKycWorkflowId = data.diditKycWorkflowId || data.kycWorkflowId || data.kyc_workflow_id || "";
            if (rawKycWorkflowId && String(rawKycWorkflowId).trim()) {
                kycWorkflowId = String(rawKycWorkflowId).trim();
            }
            const rawKybWorkflowId = data.diditKybWorkflowId || data.kybWorkflowId || data.kyb_workflow_id || "";
            if (rawKybWorkflowId && String(rawKybWorkflowId).trim()) {
                kybWorkflowId = String(rawKybWorkflowId).trim();
            }
        }
        catch (_) { }
    }
    return { apiKey, kycUrl, kybUrl, kycWorkflowId, kybWorkflowId };
}
/**
 * Anti-fraud identity deduplication & ban/debt evasion check.
 * Stores privacy-preserving SHA-256 hashes of verified national IDs, commercial licenses,
 * and business registration/TIN numbers in server-only `verified_identities`.
 * Flags the account for strict admin review if the same identity was already linked to another UID.
 */
async function recordAndCheckVerifiedIdentity(params) {
    const { db, FieldValue } = getAdmin();
    const { uid, decision, currentData = {}, updates } = params;
    const identifiers = [];
    // 1. Government ID document numbers from Didit decision
    if (Array.isArray(decision?.id_verifications)) {
        for (const item of decision.id_verifications) {
            const docNum = (item?.document_number || item?.personal_number || "").toString().trim();
            if (docNum.length >= 5) {
                identifiers.push({ type: "gov_id", value: docNum });
            }
        }
    }
    // 2. Fallback from profile KYC fields
    const profileIdDoc = (currentData.idDocumentNumber || updates.idDocumentNumber || "").toString().trim();
    if (profileIdDoc.length >= 5) {
        identifiers.push({ type: "gov_id", value: profileIdDoc });
    }
    // 3. Commercial driving license number
    const licenseNum = (currentData.licenseNumber || updates.licenseNumber || "").toString().trim();
    if (licenseNum.length >= 5) {
        identifiers.push({ type: "cdl", value: licenseNum });
    }
    // 4. KYB business registration / TIN numbers
    const regNum = (updates.businessRegistrationNumber ||
        currentData.businessRegistrationNumber ||
        currentData.registrationNumber ||
        "").toString().trim();
    if (regNum.length >= 5) {
        identifiers.push({ type: "biz_reg", value: regNum });
    }
    const taxNum = (updates.taxNumber || currentData.taxNumber || "").toString().trim();
    if (taxNum.length >= 5) {
        identifiers.push({ type: "biz_tax", value: taxNum });
    }
    if (identifiers.length === 0) {
        return { flagged: false, reason: "", linkedUids: [] };
    }
    // Deduplicate hashes within this call
    const uniqueHashes = new Map();
    for (const item of identifiers) {
        const hash = hashIdentityValue(item.type, item.value);
        uniqueHashes.set(`${item.type}_${hash}`, item.type);
    }
    const linkedUids = new Set();
    const matchedTypes = new Set();
    let hasRiskyPriorAccount = false;
    const riskNotes = [];
    for (const [docKey, idType] of uniqueHashes.entries()) {
        const idRef = db.collection("verified_identities").doc(docKey);
        const idSnap = await idRef.get();
        const existingUids = idSnap.exists && Array.isArray(idSnap.data()?.uids)
            ? idSnap.data().uids.map((u) => String(u))
            : [];
        const otherUids = existingUids.filter((other) => other && other !== uid);
        if (otherUids.length > 0) {
            matchedTypes.add(idType);
            for (const otherUid of otherUids) {
                linkedUids.add(otherUid);
                try {
                    const otherSnap = await db.collection("drivers").doc(otherUid).get();
                    const otherData = otherSnap.exists ? otherSnap.data() || {} : {};
                    const otherStatus = String(otherData.status || "").toLowerCase();
                    const otherOwed = Number(otherData.commissionOwed || 0);
                    if (otherStatus === "suspended" || otherStatus === "blocked" || otherStatus === "disabled") {
                        hasRiskyPriorAccount = true;
                        riskNotes.push(`Prior account ${otherUid} is ${otherStatus}`);
                    }
                    else if (otherOwed > 0.005) {
                        hasRiskyPriorAccount = true;
                        riskNotes.push(`Prior account ${otherUid} has unsettled commission (${otherOwed.toFixed(2)})`);
                    }
                    else if (otherData.deletionRequested === true) {
                        riskNotes.push(`Prior account ${otherUid} was previously deleted`);
                    }
                }
                catch (_) { }
            }
        }
        const updatedUids = Array.from(new Set([...existingUids, uid]));
        await idRef.set({
            type: idType,
            uids: updatedUids,
            lastSeenUid: uid,
            updatedAt: FieldValue.serverTimestamp(),
            ...(idSnap.exists ? {} : { createdAt: FieldValue.serverTimestamp() }),
        }, { merge: true });
    }
    if (linkedUids.size === 0) {
        return { flagged: false, reason: "", linkedUids: [] };
    }
    const linkedList = Array.from(linkedUids);
    const typeSummary = Array.from(matchedTypes).join(", ");
    const reason = hasRiskyPriorAccount
        ? `Duplicate verified identity (${typeSummary}) matched flagged/unsettled prior account(s): ${riskNotes.join("; ")}`
        : `Duplicate verified identity (${typeSummary}) previously linked to account(s): ${linkedList.join(", ")}`;
    updates.fraudFlag = true;
    updates.fraudFlagReason = reason;
    updates.fraudLinkedUids = linkedList;
    updates.adminApprovalStatus = "pending";
    updates.adminApproved = false;
    try {
        await db.collection("fraud_alerts").add({
            uid,
            alertType: hasRiskyPriorAccount ? "ban_or_debt_evasion_suspected" : "duplicate_verified_identity",
            severity: hasRiskyPriorAccount ? "high" : "medium",
            matchedTypes: Array.from(matchedTypes),
            linkedUids: linkedList,
            reason,
            status: "open",
            createdAt: FieldValue.serverTimestamp(),
        });
    }
    catch (alertErr) {
        logger.error("Failed writing fraud_alerts entry:", alertErr);
    }
    logger.warn(`[ANTI-FRAUD] Flagged UID ${uid}: ${reason}`);
    return { flagged: true, reason, linkedUids: linkedList };
}
// ================= HELPER: GET PAYSTACK KEYS =================
/**
 * Fetches the Paystack Secret Key & Public Key from Firestore (`app_settings/payment_gateway`).
 * Supports liveSecretKey and livePublicKey configured in app_settings/payment_gateway.
 */
async function getPaystackKeys() {
    const { db } = getAdmin();
    const extractFromData = (data) => {
        if (!data || typeof data !== "object")
            return null;
        const isSandbox = data.isPaystackSandboxMode === true || data.isSandbox === true || data.isLive === false;
        const liveSecret = (data.liveSecretKey ||
            data.paystackLiveSecretKey ||
            data.secretKey ||
            data.secret_key ||
            "").toString().trim();
        const testSecret = (data.testSecretKey ||
            data.paystackTestSecretKey ||
            "").toString().trim();
        const livePublic = (data.livePublicKey ||
            data.paystackLivePublicKey ||
            data.publicKey ||
            data.public_key ||
            "").toString().trim();
        const testPublic = (data.testPublicKey ||
            data.paystackTestPublicKey ||
            "").toString().trim();
        const secretKey = isSandbox && testSecret ? testSecret : (liveSecret || testSecret);
        const publicKey = isSandbox && testPublic ? testPublic : (livePublic || testPublic);
        if (secretKey) {
            return { secretKey, publicKey };
        }
        return null;
    };
    // 1. Primary: app_settings/payment_gateway document
    const gatewayDoc = await db.collection("app_settings").doc("payment_gateway").get();
    if (gatewayDoc.exists) {
        const keys = extractFromData(gatewayDoc.data());
        if (keys)
            return keys;
        // Check if there is a nested subcollection under app_settings/payment_gateway
        try {
            const subCols = await gatewayDoc.ref.listCollections();
            for (const col of subCols) {
                const snap = await col.limit(5).get();
                for (const doc of snap.docs) {
                    const subKeys = extractFromData(doc.data());
                    if (subKeys)
                        return subKeys;
                }
            }
        }
        catch (_) { }
    }
    // 2. Fallback: scan all docs in app_settings in case keys or payment_gateway subcollection are nested
    try {
        const appSettingsSnap = await db.collection("app_settings").get();
        for (const doc of appSettingsSnap.docs) {
            const keys = extractFromData(doc.data());
            if (keys)
                return keys;
            try {
                const subSnap = await doc.ref.collection("payment_gateway").limit(5).get();
                for (const subDoc of subSnap.docs) {
                    const subKeys = extractFromData(subDoc.data());
                    if (subKeys)
                        return subKeys;
                }
            }
            catch (_) { }
        }
    }
    catch (_) { }
    // 3. Fallback: top-level payment_gateway collection or collectionGroup
    try {
        const pgSnap = await db.collectionGroup("payment_gateway").limit(5).get();
        for (const doc of pgSnap.docs) {
            const keys = extractFromData(doc.data());
            if (keys)
                return keys;
        }
    }
    catch (_) { }
    // 4. Fallback: Settings/GLOBAL_SETTINGS or Settings/payment_gateway
    const globalDoc = await db.doc(SETTINGS_DOC_PATH).get();
    if (globalDoc.exists) {
        const keys = extractFromData(globalDoc.data());
        if (keys)
            return keys;
    }
    throw new Error("Paystack Secret Key not found in Firestore (app_settings/payment_gateway).");
}
async function getPaystackSecretKey() {
    const { secretKey } = await getPaystackKeys();
    return secretKey;
}
/**
 * Helper to perform POST requests to Paystack API using native fetch.
 */
async function paystackPost(endpoint, secretKey, payload) {
    const response = await fetch(`https://api.paystack.co${endpoint}`, {
        method: "POST",
        headers: {
            Authorization: `Bearer ${secretKey}`,
            "Content-Type": "application/json",
        },
        body: JSON.stringify(payload),
    });
    const data = await response.json().catch(() => ({}));
    if (!response.ok) {
        const errMsg = data?.message || data?.data?.message || `Paystack HTTP ${response.status}`;
        const err = new Error(errMsg);
        err.responseData = data;
        throw err;
    }
    return data;
}
/**
 * Helper to perform GET requests to Paystack API using native fetch.
 */
async function paystackGet(endpoint, secretKey) {
    const response = await fetch(`https://api.paystack.co${endpoint}`, {
        method: "GET",
        headers: {
            Authorization: `Bearer ${secretKey}`,
            "Content-Type": "application/json",
        },
    });
    const data = await response.json().catch(() => ({}));
    if (!response.ok) {
        const errMsg = data?.message || data?.data?.message || `Paystack HTTP ${response.status}`;
        const err = new Error(errMsg);
        err.responseData = data;
        throw err;
    }
    return data;
}
/**
 * Idempotently settles a driver's platform commission fee in Firestore when Paystack confirms payment.
 */
async function settleDriverCommissionInFirestore(params) {
    const { db, FieldValue } = getAdmin();
    const { driverId, reference, usdAmount, ghsAmount, phone, network } = params;
    if (!driverId || !reference)
        return;
    const driverRef = db.collection("drivers").doc(driverId);
    const txId = `paystack_${reference}`;
    const txRef = driverRef.collection("transactions").doc(txId);
    const existingTx = await txRef.get();
    if (existingTx.exists) {
        logger.info(`Commission settlement ${txId} already recorded for driver ${driverId}.`);
        return;
    }
    const driverSnap = await driverRef.get();
    if (!driverSnap.exists)
        return;
    const driverData = driverSnap.data() || {};
    const currentCommissionOwed = Number(driverData.commissionOwed || 0);
    const currentCommissionPaid = Number(driverData.totalCommissionPaid || 0);
    // If usdAmount was passed in metadata, use it; otherwise if currentCommissionOwed > 0, settle currentCommissionOwed
    const effectiveUsdPaid = usdAmount > 0 ? usdAmount : currentCommissionOwed;
    const newCommissionOwed = Math.max(0, currentCommissionOwed - effectiveUsdPaid);
    const newCommissionPaid = currentCommissionPaid + effectiveUsdPaid;
    const timestampMs = Date.now();
    await driverRef.set({
        commissionOwed: newCommissionOwed,
        totalCommissionPaid: newCommissionPaid,
        isCommissionBlocked: newCommissionOwed > 0.005,
        lastSettledAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    await txRef.set({
        id: txId,
        reference: reference,
        type: "commission_settlement",
        amount: effectiveUsdPaid,
        amountGhs: ghsAmount,
        network: network || "Paystack",
        phone: phone || "",
        status: "success",
        timestamp: FieldValue.serverTimestamp(),
        createdAtMs: timestampMs,
    }, { merge: true });
}
/**
 * Idempotently marks a booking as paid online via Paystack so Customer, Driver, and Admin see it immediately.
 * Runs with Firebase Admin SDK (bypasses client Firestore Security Rules).
 */
async function settleBookingTripPaymentInFirestore(params) {
    const { db, messaging, FieldValue } = getAdmin();
    const { bookingId, userId, reference, usdAmount, ghsAmount, phone, network, channel } = params;
    if (!bookingId || !reference)
        return false;
    const bookingRef = db.collection("bookings").doc(bookingId);
    const bookingSnap = await bookingRef.get();
    if (!bookingSnap.exists) {
        logger.warn(`Booking ${bookingId} not found when settling trip payment ${reference}`);
        return false;
    }
    const bookingData = bookingSnap.data() || {};
    if (bookingData.paymentStatus === "paid" && bookingData.paymentReference === reference) {
        logger.info(`Booking ${bookingId} already marked paid for reference ${reference}.`);
        return true;
    }
    const normalizedStatus = (bookingData.status || "").toString().toLowerCase().trim();
    const isDelivered = normalizedStatus === "delivered" || normalizedStatus === "completed";
    const resolvedUsd = usdAmount > 0 ? usdAmount : Number(bookingData.price || 0);
    const methodLabel = (channel || "").toLowerCase() === "card"
        ? "Paystack Card (Online)"
        : "Paystack (Online)";
    await bookingRef.set({
        initialPaymentMethod: bookingData.initialPaymentMethod || bookingData.paymentMethod || "Cash on Delivery",
        paymentMethod: methodLabel,
        paymentStatus: "paid",
        paidOnline: true,
        paymentReference: reference,
        paymentChannel: channel || "paystack",
        paymentNetwork: network || "Paystack",
        paymentPhone: phone || "",
        paidAmountGhs: ghsAmount,
        paidAmountUsd: resolvedUsd,
        paidByUserId: userId || bookingData.userId || "",
        paidAt: FieldValue.serverTimestamp(),
        driverPayoutStatus: isDelivered ? "ready_for_payout" : "pending_delivery",
        updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    // Notify assigned driver immediately so they know NOT to collect cash on delivery
    const driverId = (bookingData.driverId || "").toString().trim();
    if (driverId) {
        try {
            const driverSnap = await db.collection("drivers").doc(driverId).get();
            const fcmToken = driverSnap.data()?.fcmToken;
            if (fcmToken) {
                const displayId = bookingData.bookingId || bookingId;
                await messaging.send({
                    token: fcmToken,
                    notification: {
                        title: "Trip Paid Online ✅",
                        body: `Customer paid online for Manifest #${displayId}. Do NOT collect cash on delivery.`,
                    },
                    data: {
                        type: "booking_paid",
                        bookingId,
                        targetId: bookingId,
                    },
                });
            }
        }
        catch (notifyErr) {
            logger.warn(`Failed to notify driver ${driverId} of online payment:`, notifyErr?.message);
        }
    }
    return true;
}
// ================= INITIALIZE PAYMENT =================
exports.initializePayment = (0, https_1.onCall)(async (request) => {
    try {
        const authUid = requireAuth(request);
        const { email, amount, callback_url, metadata } = request.data || {};
        if (!email || !amount) {
            throw new https_1.HttpsError("invalid-argument", "Missing required fields (email, amount)");
        }
        const validAmount = validatePositiveAmount(amount);
        const { secretKey, publicKey } = await getPaystackKeys();
        const isTripPayment = metadata?.type === "trip_payment" || Boolean(metadata?.bookingId);
        // Always bind payment metadata to the authenticated caller (never trust client-spoofed userId/driverId)
        const safeMetadata = {
            ...(metadata && typeof metadata === "object" ? metadata : {}),
            userId: authUid,
            ...(isTripPayment ? {} : { driverId: authUid }),
        };
        const responseData = await paystackPost("/transaction/initialize", secretKey, {
            email: String(email).trim(),
            amount: Math.round(validAmount * 100),
            currency: "GHS",
            callback_url: callback_url || "https://availprime.com/paystack-redirect",
            metadata: safeMetadata,
        });
        return {
            authorization_url: responseData.data.authorization_url,
            access_code: responseData.data.access_code,
            reference: responseData.data.reference,
            publicKey: publicKey,
        };
    }
    catch (error) {
        if (error instanceof https_1.HttpsError)
            throw error;
        logger.error("INIT ERROR:", error.responseData || error.message);
        throw new https_1.HttpsError("internal", error.responseData?.message || error.message || "Failed to initialize payment");
    }
});
// ================= VERIFY PAYMENT =================
exports.verifyPaystackPayment = (0, https_1.onCall)(async (request) => {
    try {
        const authUid = requireAuth(request);
        const { reference, usdAmount, phone, network, type, bookingId } = request.data || {};
        const effectiveUserId = authUid;
        if (!reference || typeof reference !== "string" || !reference.trim()) {
            throw new https_1.HttpsError("invalid-argument", "Missing reference");
        }
        const cleanReference = reference.trim();
        const { db, FieldValue } = getAdmin();
        const secretKey = await getPaystackSecretKey();
        const paymentRef = db.collection("Payments").doc(cleanReference);
        const existingDoc = await paymentRef.get();
        if (existingDoc.exists) {
            const existingData = existingDoc.data() || {};
            const existingOwner = String(existingData.userId || existingData.driverId || "");
            if (existingOwner && existingOwner !== effectiveUserId) {
                throw new https_1.HttpsError("permission-denied", "Payment reference does not belong to this account.");
            }
            if (existingData.status === "success") {
                const existingBookingId = (bookingId || existingData.bookingId || "").toString().trim();
                const isExistingTrip = type === "trip_payment" ||
                    existingData.type === "trip_payment" ||
                    Boolean(existingBookingId);
                let bookingSettled = false;
                if (isExistingTrip && existingBookingId) {
                    if (!existingData.bookingId) {
                        await paymentRef.set({ bookingId: existingBookingId, type: "trip_payment" }, { merge: true });
                    }
                    bookingSettled = await settleBookingTripPaymentInFirestore({
                        bookingId: existingBookingId,
                        userId: effectiveUserId,
                        reference: cleanReference,
                        usdAmount: Number(usdAmount || existingData.usdAmount || 0),
                        ghsAmount: Number(existingData.amount || 0),
                        phone: phone || existingData.phone,
                        network: network || existingData.network,
                        channel: existingData.channel,
                    });
                }
                else if (type === "commission_settlement" || existingData.type === "commission_settlement") {
                    await settleDriverCommissionInFirestore({
                        driverId: effectiveUserId,
                        reference: cleanReference,
                        usdAmount: Number(usdAmount || existingData.usdAmount || 0),
                        ghsAmount: Number(existingData.amount || 0),
                        phone: phone || existingData.phone,
                        network: network || existingData.network,
                    });
                }
                return {
                    success: true,
                    isPending: false,
                    status: "success",
                    reference: cleanReference,
                    amount: existingData.amount || 0,
                    channel: existingData.channel || "",
                    bookingSettled,
                };
            }
        }
        const responseData = await paystackGet(`/transaction/verify/${encodeURIComponent(cleanReference)}`, secretKey);
        const paymentData = responseData?.data;
        if (!paymentData) {
            return { success: false, isPending: false, message: "Transaction data not found" };
        }
        // Verify Paystack transaction metadata belongs to caller (prevents replaying another user's reference)
        const meta = paymentData.metadata || {};
        const metaOwner = String(meta.userId || meta.user_id || meta.driverId || "");
        if (metaOwner && metaOwner !== effectiveUserId) {
            throw new https_1.HttpsError("permission-denied", "Payment reference does not belong to this account.");
        }
        // Convert amount back from Pesewas/Kobo to normal currency
        const normalAmount = Number(paymentData.amount || 0) / 100;
        const resolvedBookingId = (bookingId || meta.bookingId || "").toString().trim();
        const isTripPayment = type === "trip_payment" ||
            meta.type === "trip_payment" ||
            Boolean(resolvedBookingId);
        const isCommission = !isTripPayment &&
            (type === "commission_settlement" || meta.type === "commission_settlement");
        const resolvedUsdAmount = Number(usdAmount || meta.usdAmount || 0);
        const resolvedPhone = phone || meta.phone || paymentData.authorization?.mobile_money_number || "";
        const resolvedNetwork = network || meta.network || paymentData.authorization?.bank || "Mobile Money";
        if (paymentData.status === "success") {
            await paymentRef.set({
                userId: effectiveUserId,
                ...(resolvedBookingId ? { bookingId: resolvedBookingId } : {}),
                reference: cleanReference,
                amount: normalAmount,
                usdAmount: resolvedUsdAmount,
                type: isTripPayment ? "trip_payment" : (isCommission ? "commission_settlement" : (meta.type || "payment")),
                paymentMethod: isTripPayment ? "Paystack (Online)" : resolvedNetwork,
                phone: resolvedPhone,
                network: resolvedNetwork,
                status: "success",
                channel: paymentData.channel || "",
                createdAt: FieldValue.serverTimestamp(),
            }, { merge: true });
            let bookingSettled = false;
            if (isTripPayment && resolvedBookingId) {
                bookingSettled = await settleBookingTripPaymentInFirestore({
                    bookingId: resolvedBookingId,
                    userId: effectiveUserId,
                    reference: cleanReference,
                    usdAmount: resolvedUsdAmount,
                    ghsAmount: normalAmount,
                    phone: resolvedPhone,
                    network: resolvedNetwork,
                    channel: paymentData.channel || "",
                });
            }
            else if (isCommission) {
                await settleDriverCommissionInFirestore({
                    driverId: effectiveUserId,
                    reference: cleanReference,
                    usdAmount: resolvedUsdAmount,
                    ghsAmount: normalAmount,
                    phone: resolvedPhone,
                    network: resolvedNetwork,
                });
            }
            return {
                success: true,
                isPending: false,
                status: "success",
                ...paymentData,
                amount: normalAmount,
                bookingSettled,
            };
        }
        if (paymentData.status === "pending" ||
            paymentData.status === "pay_offline" ||
            paymentData.status === "ongoing" ||
            paymentData.status === "send_otp" ||
            paymentData.status === "processing") {
            return {
                success: false,
                isPending: true,
                status: paymentData.status,
                message: paymentData.gateway_response || "Payment is pending authorization on mobile device",
                ...paymentData,
                amount: normalAmount,
            };
        }
        return {
            success: false,
            isPending: false,
            status: paymentData.status,
            message: paymentData.gateway_response || "Payment not successful",
            ...paymentData,
        };
    }
    catch (error) {
        if (error instanceof https_1.HttpsError)
            throw error;
        logger.error("VERIFY ERROR:", error.responseData || error.message);
        throw new https_1.HttpsError("internal", error.responseData?.message || error.message);
    }
});
// ================= CHARGE WITH SAVED AUTHORIZATION =================
exports.chargeWithAuthorization = (0, https_1.onCall)(async (request) => {
    try {
        const authUid = requireAuth(request);
        const { email, amount, authorization_code, metadata } = request.data || {};
        if (!email || !amount || !authorization_code) {
            throw new https_1.HttpsError("invalid-argument", "Missing required fields (email, amount, authorization_code)");
        }
        const validAmount = validatePositiveAmount(amount);
        const secretKey = await getPaystackSecretKey();
        const responseData = await paystackPost("/transaction/charge_authorization", secretKey, {
            email: String(email).trim(),
            amount: Math.round(validAmount * 100),
            authorization_code: String(authorization_code).trim(),
            currency: "GHS",
            metadata: {
                ...(metadata && typeof metadata === "object" ? metadata : {}),
                userId: authUid,
                driverId: authUid,
            },
        });
        return {
            status: responseData.status,
            data: {
                status: responseData.data.status,
                reference: responseData.data.reference,
                message: responseData.data.gateway_response || responseData.message,
            },
        };
    }
    catch (error) {
        if (error instanceof https_1.HttpsError)
            throw error;
        throw new https_1.HttpsError("internal", error.responseData?.message || error.message);
    }
});
// ================= SUBMIT PAYSTACK OTP (CARD) =================
exports.submitPaystackOtp = (0, https_1.onCall)(async (request) => {
    try {
        requireAuth(request);
        const { otp, reference } = request.data || {};
        if (!otp || !reference) {
            throw new https_1.HttpsError("invalid-argument", "Missing OTP or reference");
        }
        const secretKey = await getPaystackSecretKey();
        const responseData = await paystackPost("/transaction/submit_otp", secretKey, {
            otp: String(otp).trim(),
            reference: String(reference).trim(),
        });
        return {
            status: responseData.status,
            data: {
                status: responseData.data.status,
                reference: responseData.data.reference,
            },
        };
    }
    catch (error) {
        if (error instanceof https_1.HttpsError)
            throw error;
        logger.error("OTP Submission Error:", error.responseData?.message || error.message);
        throw new https_1.HttpsError("internal", error.responseData?.message || "OTP verification failed");
    }
});
// ================= SUBMIT MOMO OTP =================
exports.submitMoMoOtp = (0, https_1.onCall)(async (request) => {
    try {
        requireAuth(request);
        const { otp, reference } = request.data || {};
        if (!otp || !reference) {
            throw new https_1.HttpsError("invalid-argument", "Missing OTP or reference");
        }
        const secretKey = await getPaystackSecretKey();
        const responseData = await paystackPost("/charge/submit_otp", secretKey, {
            otp: String(otp).trim(),
            reference: String(reference).trim(),
        });
        return {
            status: responseData.status,
            data: {
                status: responseData.data.status,
                reference: responseData.data.reference,
            },
        };
    }
    catch (error) {
        if (error instanceof https_1.HttpsError)
            throw error;
        logger.error("MoMo OTP Error:", error.responseData || error.message);
        throw new https_1.HttpsError("internal", error.responseData?.message || "OTP verification failed");
    }
});
// ================= CHARGE MOBILE MONEY =================
exports.chargeMobileMoney = (0, https_1.onCall)(async (request) => {
    try {
        const authUid = requireAuth(request);
        const { email, amount, phone, network, metadata } = request.data || {};
        if (!email || !amount || !phone || !network) {
            throw new https_1.HttpsError("invalid-argument", "Missing required fields (email, amount, phone, network)");
        }
        const validAmount = validatePositiveAmount(amount);
        const secretKey = await getPaystackSecretKey();
        const mapNetwork = (net) => {
            const cleaned = net.toLowerCase().trim();
            if (cleaned.includes("mtn"))
                return "mtn";
            if (cleaned.includes("telecel") || cleaned.includes("vodafone") || cleaned === "vod")
                return "vod";
            if (cleaned.includes("airtel") || cleaned.includes("tigo") || cleaned === "atl" || cleaned === "at")
                return "atl";
            return "mtn";
        };
        // Normalize phone to local 10-digit Ghana format (0XXXXXXXXX) required by Paystack Ghana MoMo charge API
        const formatLocalGhanaPhone = (rawPhone) => {
            const digits = rawPhone.replace(/\D/g, "");
            if (digits.startsWith("233") && digits.length >= 12) {
                return "0" + digits.substring(3);
            }
            if (digits.length === 9 && !digits.startsWith("0")) {
                return "0" + digits;
            }
            return digits || rawPhone.trim();
        };
        const provider = mapNetwork(network);
        const localPhone = formatLocalGhanaPhone(phone.toString());
        const isTripPayment = metadata?.type === "trip_payment" || Boolean(metadata?.bookingId);
        const chargePayload = (phoneToUse) => ({
            email: String(email).trim(),
            amount: Math.round(validAmount * 100),
            currency: "GHS",
            mobile_money: {
                phone: phoneToUse,
                provider,
            },
            metadata: {
                ...(metadata && typeof metadata === "object" ? metadata : {}),
                userId: authUid,
                ...(isTripPayment ? {} : { driverId: authUid }),
                phone: localPhone,
                network,
            },
        });
        let responseData;
        try {
            responseData = await paystackPost("/charge", secretKey, chargePayload(localPhone));
        }
        catch (firstErr) {
            // Fallback: if Paystack requests international format 233XXXXXXXXX, try that automatically
            const intlPhone = localPhone.startsWith("0") ? "233" + localPhone.substring(1) : localPhone;
            if (intlPhone !== localPhone) {
                responseData = await paystackPost("/charge", secretKey, chargePayload(intlPhone));
            }
            else {
                throw firstErr;
            }
        }
        return {
            status: responseData.status,
            data: responseData.data,
        };
    }
    catch (error) {
        if (error instanceof https_1.HttpsError)
            throw error;
        logger.error("MOMO CHARGE ERROR:", error.responseData || error.message);
        throw new https_1.HttpsError("internal", error.responseData?.data?.message || error.responseData?.message || error.message || "MoMo charge failed");
    }
});
// ================= PAYSTACK WEBHOOK =================
exports.paystackWebhook = (0, https_1.onRequest)({ cors: false, invoker: "public" }, async (req, res) => {
    try {
        logger.info("🔥 PAYSTACK WEBHOOK HIT");
        const secret = await getPaystackSecretKey();
        const hash = crypto
            .createHmac("sha512", secret)
            .update(req.rawBody)
            .digest("hex");
        const signature = String(req.headers["x-paystack-signature"] || "");
        if (!safeCompareSignatures(hash, signature)) {
            logger.error("❌ Invalid Paystack webhook signature");
            res.status(401).send("Invalid signature");
            return;
        }
        const event = req.body;
        logger.info("PAYSTACK EVENT:", event?.event);
        if (event?.event === "charge.success") {
            const paymentData = event.data;
            const { db, FieldValue } = getAdmin();
            const reference = paymentData.reference;
            const meta = paymentData.metadata || {};
            const userId = meta.userId ||
                meta.user_id ||
                meta.driverId ||
                null;
            if (!userId) {
                logger.warn("❌ No userId/driverId in webhook metadata");
                res.status(200).send("No userId");
                return;
            }
            const paymentRef = db.collection("Payments").doc(reference);
            const existingDoc = await paymentRef.get();
            const normalAmount = Number(paymentData.amount || 0) / 100;
            const resolvedBookingId = (meta.bookingId || "").toString().trim();
            const isTripPayment = meta.type === "trip_payment" || Boolean(resolvedBookingId);
            const resolvedPhone = meta.phone || paymentData.authorization?.mobile_money_number || "";
            const resolvedNetwork = meta.network || paymentData.authorization?.bank || "Mobile Money";
            if (!existingDoc.exists) {
                await paymentRef.set({
                    userId,
                    ...(resolvedBookingId ? { bookingId: resolvedBookingId } : {}),
                    reference,
                    amount: normalAmount,
                    usdAmount: Number(meta.usdAmount || 0),
                    type: isTripPayment ? "trip_payment" : (meta.type || "payment"),
                    paymentMethod: isTripPayment ? "Paystack (Online)" : resolvedNetwork,
                    phone: resolvedPhone,
                    network: resolvedNetwork,
                    channel: paymentData.channel || "",
                    status: "success",
                    createdAt: FieldValue.serverTimestamp(),
                });
            }
            else if (resolvedBookingId && !existingDoc.data()?.bookingId) {
                await paymentRef.set({ bookingId: resolvedBookingId, type: "trip_payment" }, { merge: true });
            }
            if (isTripPayment && resolvedBookingId) {
                await settleBookingTripPaymentInFirestore({
                    bookingId: resolvedBookingId,
                    userId,
                    reference,
                    usdAmount: Number(meta.usdAmount || 0),
                    ghsAmount: normalAmount,
                    phone: resolvedPhone,
                    network: resolvedNetwork,
                    channel: paymentData.channel || "",
                });
            }
            else if (meta.type === "commission_settlement" || meta.driverId) {
                await settleDriverCommissionInFirestore({
                    driverId: meta.driverId || userId,
                    reference,
                    usdAmount: Number(meta.usdAmount || 0),
                    ghsAmount: normalAmount,
                    phone: resolvedPhone,
                    network: resolvedNetwork,
                });
            }
        }
        res.status(200).send("OK");
    }
    catch (error) {
        logger.error("❌ Paystack Webhook error:", error.message);
        res.status(500).send("Error");
    }
});
/**
 * Utility to fetch DIDIT_WEBHOOK_SECRET from process.env or Firestore settings.
 */
async function getDiditWebhookSecret() {
    const envSecret = process.env.DIDIT_WEBHOOK_SECRET;
    if (envSecret && envSecret.trim().length > 0) {
        return envSecret.trim();
    }
    try {
        const { db } = getAdmin();
        const doc1 = await db.doc(SETTINGS_DOC_PATH).get();
        if (doc1.exists && doc1.data()?.diditWebhookSecret) {
            return doc1.data().diditWebhookSecret.trim();
        }
        const doc2 = await db.doc("app_settings/didit_settings").get();
        if (doc2.exists && doc2.data()?.diditWebhookSecret) {
            return doc2.data().diditWebhookSecret.trim();
        }
    }
    catch (err) {
        logger.error("Error reading diditWebhookSecret from Firestore settings:", err);
    }
    return "";
}
/**
 * Constant-time comparison to prevent timing attacks on HMAC signatures.
 */
function safeCompareSignatures(a, b) {
    if (!a || !b)
        return false;
    const bufA = Buffer.from(a.trim().toLowerCase(), "utf8");
    const bufB = Buffer.from(b.trim().toLowerCase(), "utf8");
    if (bufA.length !== bufB.length)
        return false;
    return crypto.timingSafeEqual(bufA, bufB);
}
/**
 * Helper to produce sorted, unicode-preserved canonical JSON representation
 * of an object for X-Signature-V2 HMAC validation.
 */
function canonicalizeJson(obj) {
    if (obj === null || typeof obj !== "object") {
        return JSON.stringify(obj);
    }
    if (Array.isArray(obj)) {
        return "[" + obj.map(canonicalizeJson).join(",") + "]";
    }
    const sortedKeys = Object.keys(obj).sort();
    const pairs = sortedKeys.map((key) => `${JSON.stringify(key)}:${canonicalizeJson(obj[key])}`);
    return "{" + pairs.join(",") + "}";
}
/**
 * Extracts warning and rejection details from Didit decision object V3.
 */
function extractDecisionWarnings(decision, body) {
    if (!decision && !body)
        return "Verification declined by Didit.";
    const warnings = [];
    const target = decision || body || {};
    if (Array.isArray(target.decline_reasons)) {
        warnings.push(...target.decline_reasons);
    }
    if (Array.isArray(body?.decline_reasons)) {
        warnings.push(...body.decline_reasons);
    }
    if (Array.isArray(target.warnings)) {
        warnings.push(...target.warnings);
    }
    if (target.decline_reason && typeof target.decline_reason === "string") {
        warnings.push(target.decline_reason);
    }
    if (target.rejection_reason && typeof target.rejection_reason === "string") {
        warnings.push(target.rejection_reason);
    }
    if (Array.isArray(target.reviews)) {
        target.reviews.forEach((r) => {
            if (r.comment)
                warnings.push(r.comment);
            if (r.reason)
                warnings.push(r.reason);
        });
    }
    const checkArrays = [
        "id_verifications",
        "liveness_checks",
        "face_matches",
        "aml_screenings",
        "poa_verifications",
        "database_validations",
        "business_verifications",
        "registry_checks",
    ];
    for (const key of checkArrays) {
        if (Array.isArray(target[key])) {
            target[key].forEach((item) => {
                if (item.warnings && Array.isArray(item.warnings)) {
                    warnings.push(...item.warnings);
                }
                if (item.decline_reasons && Array.isArray(item.decline_reasons)) {
                    warnings.push(...item.decline_reasons);
                }
                if (item.status && item.status !== "Approved" && item.status !== "PASSED") {
                    warnings.push(`${key}: ${item.status}`);
                }
            });
        }
    }
    const unique = Array.from(new Set(warnings.filter((w) => Boolean(w && String(w).trim()))));
    return unique.length > 0 ? unique.join("; ") : "Verification declined.";
}
/**
 * POST /diditWebhook
 * Real-time Didit identity, business entity, and transaction event webhook handler.
 */
exports.diditWebhook = (0, https_1.onRequest)({ cors: false, invoker: "public" }, async (req, res) => {
    if (req.method !== "POST") {
        res.status(405).send("Method Not Allowed");
        return;
    }
    // 1. Read raw request body (Buffer and string)
    const rawBodyBuffer = req.rawBody || Buffer.from(JSON.stringify(req.body || {}));
    const rawBodyString = rawBodyBuffer.toString("utf8");
    let body;
    try {
        body = JSON.parse(rawBodyString);
    }
    catch (err) {
        logger.error("Failed to parse Didit webhook raw body as JSON:", rawBodyString);
        res.status(400).send("Invalid JSON body");
        return;
    }
    const secret = await getDiditWebhookSecret();
    // Header signatures
    const sigV2Header = req.headers["x-signature-v2"] || "";
    const sigV1Header = req.headers["x-signature"] || "";
    const sigSimpleHeader = req.headers["x-signature-simple"] || "";
    // 2. Verify HMAC-SHA256 signature if secret is present
    if (secret) {
        let isSignatureValid = false;
        // Option A: X-Signature-V2 (Canonical JSON) - Recommended
        if (sigV2Header) {
            const canonicalPayload = canonicalizeJson(body);
            const computedSigV2 = crypto
                .createHmac("sha256", secret)
                .update(canonicalPayload, "utf8")
                .digest("hex");
            isSignatureValid = safeCompareSignatures(computedSigV2, sigV2Header);
        }
        // Option B: X-Signature (Raw bytes)
        if (!isSignatureValid && sigV1Header) {
            const computedSigV1 = crypto
                .createHmac("sha256", secret)
                .update(rawBodyBuffer)
                .digest("hex");
            isSignatureValid = safeCompareSignatures(computedSigV1, sigV1Header);
        }
        // Option C: X-Signature-Simple (Fallback)
        if (!isSignatureValid && sigSimpleHeader) {
            const simpleString = `${body.timestamp}:${body.session_id}:${body.status}:${body.webhook_type}`;
            const computedSigSimple = crypto
                .createHmac("sha256", secret)
                .update(simpleString, "utf8")
                .digest("hex");
            isSignatureValid = safeCompareSignatures(computedSigSimple, sigSimpleHeader);
        }
        if (!isSignatureValid) {
            logger.error("Didit Webhook HMAC Signature verification failed.", {
                sigV2Header,
                sigV1Header,
                sigSimpleHeader,
                rawBodyString,
            });
            res.status(401).send("Invalid Signature");
            return;
        }
    }
    else {
        logger.warn("DIDIT_WEBHOOK_SECRET not set in Firestore settings. Proceeding with payload processing.");
    }
    // 3. Parse timestamp field if present
    let bodyTimestampSec = null;
    if (typeof body.timestamp === "number") {
        bodyTimestampSec = body.timestamp;
    }
    else if (typeof body.timestamp === "string") {
        bodyTimestampSec = Math.floor(new Date(body.timestamp).getTime() / 1000);
    }
    else if (typeof body.created_at === "number") {
        bodyTimestampSec = body.created_at;
    }
    else if (typeof body.created_at === "string") {
        bodyTimestampSec = Math.floor(new Date(body.created_at).getTime() / 1000);
    }
    if (bodyTimestampSec && !isNaN(bodyTimestampSec)) {
        const nowSec = Math.floor(Date.now() / 1000);
        if (Math.abs(nowSec - bodyTimestampSec) > 3600) {
            logger.warn(`Didit Webhook timestamp age warning (> 1h). Event timestamp: ${bodyTimestampSec}, Server timestamp: ${nowSec}`);
        }
    }
    // 4 & 5. Atomic deduplication & idempotent state update
    const { db, FieldValue } = getAdmin();
    const eventId = body.event_id || `${body.session_id}_${body.status}_${body.webhook_type}`;
    const eventRef = db.collection("DiditWebhookEvents").doc(eventId);
    const existingDoc = await eventRef.get();
    if (existingDoc.exists) {
        logger.info(`Didit Webhook event ${eventId} already processed. Returning 200 OK.`);
        res.status(200).json({ status: "ok", message: "Event already processed" });
        return;
    }
    // Atomically record event
    await eventRef.set({
        eventId,
        sessionId: body.session_id || "",
        businessSessionId: body.business_session_id || "",
        status: body.status || "",
        webhookType: body.webhook_type || "",
        vendorData: body.vendor_data || "",
        processedAt: FieldValue.serverTimestamp(),
    });
    // Log raw body and payload for auditing
    try {
        const extractedVendorData = body.vendor_data || body.vendorData || body.vendor_id || body.client_id || body.user_id || "";
        await db.collection("DiditWebhookLogs").add({
            eventId,
            sessionId: body.session_id || "",
            businessSessionId: body.business_session_id || "",
            webhookType: body.webhook_type || "",
            status: body.status || "",
            vendorData: extractedVendorData,
            rawBody: rawBodyString,
            payload: body,
            receivedAt: FieldValue.serverTimestamp(),
        });
    }
    catch (err) {
        logger.error("Error creating DiditWebhookLogs entry:", err);
    }
    // Process status & database update across Users and Sellers collections
    try {
        let targetDocRef = null;
        const vendorData = body.vendor_data ||
            body.vendorData ||
            body.vendor_id ||
            body.client_id ||
            body.user_id ||
            body.session?.vendor_data ||
            body.decision?.vendor_data ||
            "";
        // A. Match by vendor_data (User UID / Driver UID)
        let cleanUid = "";
        let isKybTrack = false;
        let isKycTrack = false;
        if (vendorData) {
            if (vendorData.startsWith("kyb_")) {
                isKybTrack = true;
                const sub = vendorData.substring(4);
                cleanUid = sub.includes("_") ? sub.split("_")[0] : sub;
            }
            else if (vendorData.startsWith("kyc_")) {
                isKycTrack = true;
                const sub = vendorData.substring(4);
                cleanUid = sub.includes("_") ? sub.split("_")[0] : sub;
            }
            else if (vendorData.includes("_")) {
                cleanUid = vendorData.split("_")[0];
            }
            else {
                cleanUid = vendorData;
            }
            const userDoc = await db.collection("Users").doc(cleanUid).get();
            if (userDoc.exists) {
                targetDocRef = userDoc.ref;
            }
            else {
                const driverDoc = await db.collection("drivers").doc(cleanUid).get();
                if (driverDoc.exists) {
                    targetDocRef = driverDoc.ref;
                }
                else {
                    const sellerDoc = await db.collection("Sellers").doc(cleanUid).get();
                    if (sellerDoc.exists) {
                        targetDocRef = sellerDoc.ref;
                    }
                    else {
                        const qUser = await db.collection("Users").where("id", "==", cleanUid).limit(1).get();
                        if (!qUser.empty) {
                            targetDocRef = qUser.docs[0].ref;
                        }
                        else {
                            const qDriver = await db.collection("drivers").where("id", "==", cleanUid).limit(1).get();
                            if (!qDriver.empty) {
                                targetDocRef = qDriver.docs[0].ref;
                            }
                        }
                    }
                }
            }
        }
        // B. Fallback: match by session_id in Users, drivers, & Sellers
        if (!targetDocRef && body.session_id) {
            const qUser = await db.collection("Users").where("diditSessionId", "==", body.session_id).limit(1).get();
            if (!qUser.empty) {
                targetDocRef = qUser.docs[0].ref;
            }
            else {
                const qDriver = await db.collection("drivers").where("diditSessionId", "==", body.session_id).limit(1).get();
                if (!qDriver.empty) {
                    targetDocRef = qDriver.docs[0].ref;
                }
                else {
                    const qSeller = await db.collection("Sellers").where("diditSessionId", "==", body.session_id).limit(1).get();
                    if (!qSeller.empty) {
                        targetDocRef = qSeller.docs[0].ref;
                    }
                }
            }
        }
        // C. Fallback: match by business_session_id
        if (!targetDocRef && body.business_session_id) {
            const qUser = await db.collection("Users").where("diditBusinessSessionId", "==", body.business_session_id).limit(1).get();
            if (!qUser.empty) {
                targetDocRef = qUser.docs[0].ref;
            }
            else {
                const qDriver = await db.collection("drivers").where("diditBusinessSessionId", "==", body.business_session_id).limit(1).get();
                if (!qDriver.empty) {
                    targetDocRef = qDriver.docs[0].ref;
                }
                else {
                    const qSeller = await db.collection("Sellers").where("diditBusinessSessionId", "==", body.business_session_id).limit(1).get();
                    if (!qSeller.empty) {
                        targetDocRef = qSeller.docs[0].ref;
                    }
                }
            }
        }
        // D. Fallback: match user whose diditStatus is 'In Progress' (active session)
        if (!targetDocRef) {
            const qUser = await db.collection("Users").where("diditStatus", "==", "In Progress").limit(1).get();
            if (!qUser.empty) {
                targetDocRef = qUser.docs[0].ref;
            }
            else {
                const qDriver = await db.collection("drivers").where("diditStatus", "==", "In Progress").limit(1).get();
                if (!qDriver.empty) {
                    targetDocRef = qDriver.docs[0].ref;
                }
                else {
                    const qSeller = await db.collection("Sellers").where("diditStatus", "==", "In Progress").limit(1).get();
                    if (!qSeller.empty) {
                        targetDocRef = qSeller.docs[0].ref;
                    }
                }
            }
        }
        if (targetDocRef) {
            const rawStatus = (body.status || body.decision?.status || "").toString();
            const statusLower = rawStatus.toLowerCase();
            const isApproved = statusLower === "approved";
            const isDeclined = statusLower === "declined" || statusLower === "rejected" || statusLower === "failed";
            const statusStr = isApproved ? "Approved" : isDeclined ? "Declined" : (rawStatus || "Unknown");
            const updates = {
                diditStatus: statusStr,
                diditWebhookType: body.webhook_type || "",
                diditUpdatedAt: FieldValue.serverTimestamp(),
                updatedAt: FieldValue.serverTimestamp(),
            };
            if (body.session_id)
                updates.diditSessionId = body.session_id;
            if (body.business_session_id)
                updates.diditBusinessSessionId = body.business_session_id;
            if (body.session_kind)
                updates.diditSessionKind = body.session_kind;
            if (body.decision)
                updates.diditDecision = body.decision;
            const targetDocSnap = await targetDocRef.get();
            const currentData = targetDocSnap.exists ? targetDocSnap.data() : {};
            const isKybSession = Boolean(isKybTrack ||
                body.business_session_id ||
                body.session_kind === "business" ||
                (body.webhook_type && body.webhook_type.toLowerCase().includes("business")) ||
                currentData?.verificationType === "kyb" ||
                (currentData?.accountType === "business" && !isKycTrack));
            const isCurrentBiz = (currentData?.accountType === "business" || currentData?.role === "agent");
            const declineReason = extractDecisionWarnings(body.decision, body);
            // Track-specific dual-track updates (KYB vs KYC)
            if (isKybSession) {
                updates.kybStatus = statusStr;
                if (body.session_id || body.business_session_id) {
                    updates.kybSessionId = body.business_session_id || body.session_id;
                }
                if (isApproved) {
                    updates.kybVerified = true;
                    if (currentData?.kybAdminApprovalStatus !== "approved") {
                        updates.kybAdminApprovalStatus = "pending";
                    }
                }
                else if (isDeclined) {
                    updates.kybVerified = false;
                    updates.kybAdminRejectionReason = declineReason;
                }
            }
            else {
                updates.kycStatus = statusStr;
                if (body.session_id) {
                    updates.kycSessionId = body.session_id;
                }
                if (isApproved) {
                    updates.kycVerified = true;
                    if (currentData?.kycAdminApprovalStatus !== "approved") {
                        updates.kycAdminApprovalStatus = "pending";
                    }
                }
                else if (isDeclined) {
                    updates.kycVerified = false;
                    updates.kycAdminRejectionReason = declineReason;
                }
            }
            // Sync top-level fields if the webhook session corresponds to the user's active profile
            const shouldUpdateTopLevel = (isKybSession && isCurrentBiz) || (!isKybSession && !isCurrentBiz);
            if (shouldUpdateTopLevel) {
                if (isApproved) {
                    updates.verificationStatus = "approved";
                    updates.verification_status = "approved";
                    updates.diditVerified = true;
                    updates.isVerified = true;
                    updates.verifiedAt = new Date().toISOString();
                    // Admin review policy: even after Didit automated KYC/KYB approval,
                    // freight operations admin must manually review and approve before activation.
                    if (currentData?.adminApprovalStatus !== "approved") {
                        updates.adminApprovalStatus = "pending";
                        updates.adminApproved = false;
                    }
                }
                else if (isDeclined) {
                    updates.verificationStatus = "declined";
                    updates.verification_status = "declined";
                    updates.diditVerified = false;
                    updates.isVerified = false;
                    updates.rejectionReason = declineReason;
                }
                else if (statusLower === "in review" || statusLower === "pending_review") {
                    updates.verificationStatus = "pending";
                    updates.verification_status = "pending_review";
                }
                else if (statusLower === "in progress" || statusLower === "in_progress") {
                    updates.verificationStatus = "pending";
                    updates.verification_status = "in_progress";
                }
                else if (statusLower === "resubmitted") {
                    updates.verificationStatus = "resubmitted";
                    updates.verification_status = "resubmitted";
                }
                else if (statusLower === "abandoned") {
                    updates.verificationStatus = "abandoned";
                    updates.verification_status = "abandoned";
                }
                else if (statusLower.includes("expired")) {
                    updates.verificationStatus = "expired";
                    updates.verification_status = "expired";
                }
                else {
                    updates.verificationStatus = statusLower;
                    updates.verification_status = statusLower;
                }
            }
            // Extract KYB business details if present in decision or webhook body
            if (body.decision?.registry_checks?.[0]?.company) {
                const comp = body.decision.registry_checks[0].company;
                if (comp.company_name)
                    updates.companyName = comp.company_name;
                if (comp.registration_number)
                    updates.businessRegistrationNumber = comp.registration_number;
                if (comp.tax_number)
                    updates.taxNumber = comp.tax_number;
                if (comp.registered_address)
                    updates.businessAddress = comp.registered_address;
            }
            else if (body.company_name) {
                updates.companyName = body.company_name;
                if (body.registration_number)
                    updates.businessRegistrationNumber = body.registration_number;
            }
            // Anti-fraud check: detect duplicate IDs/CDLs or ban/debt evasion upon approval
            const docId = cleanUid || targetDocRef.id;
            if (isApproved && docId) {
                try {
                    await recordAndCheckVerifiedIdentity({
                        uid: docId,
                        decision: body.decision,
                        currentData,
                        updates,
                    });
                }
                catch (fraudErr) {
                    logger.error("Error running duplicate identity check in diditWebhook:", fraudErr);
                }
            }
            await targetDocRef.update(updates);
            logger.info(`Successfully updated document ${targetDocRef.path} with Didit status: ${statusStr}`);
            // Ensure both Users and drivers collections stay synchronized for driver accounts
            if (docId) {
                const collectionsToSync = ["Users", "drivers"];
                for (const col of collectionsToSync) {
                    if (targetDocRef.path.startsWith(col))
                        continue;
                    try {
                        const syncDocRef = db.collection(col).doc(docId);
                        const syncSnap = await syncDocRef.get();
                        if (syncSnap.exists) {
                            await syncDocRef.set(updates, { merge: true });
                            logger.info(`Synchronized ${col}/${docId} with Didit status: ${statusStr}`);
                        }
                    }
                    catch (syncErr) {
                        logger.warn(`Could not sync ${col}/${docId}:`, syncErr);
                    }
                }
            }
        }
        else {
            logger.warn(`No target Seller/User/Driver found for vendor_data=${body.vendor_data}, session_id=${body.session_id}`);
        }
    }
    catch (err) {
        logger.error("Error updating document from Didit webhook:", err);
    }
    // Fast 2xx response
    res.status(200).json({ status: "ok", event_id: eventId });
});
// ================= SECURE SERVER-SIDE DIDIT SESSION CREATION =================
exports.createDiditSession = (0, https_1.onCall)(async (request) => {
    try {
        const authUid = requireAuth(request);
        const { db, FieldValue } = getAdmin();
        const { isKyb: requestedKyb } = request.data || {};
        const [driverSnap, userSnap] = await Promise.all([
            db.collection("drivers").doc(authUid).get(),
            db.collection("Users").doc(authUid).get(),
        ]);
        const userData = userSnap.exists ? (userSnap.data() || {}) : {};
        const driverData = driverSnap.exists ? (driverSnap.data() || {}) : {};
        const profileData = driverSnap.exists ? { ...userData, ...driverData } : userData;
        const roleLower = String(profileData.role || "").toLowerCase();
        const isBusinessProfile = String(profileData.accountType || "").toLowerCase() === "business" ||
            roleLower === "business_driver" ||
            roleLower === "business_shipper";
        const runKyb = typeof requestedKyb === "boolean" ? requestedKyb : isBusinessProfile;
        const cfg = await getDiditApiConfig();
        const targetWorkflowId = runKyb ? cfg.kybWorkflowId : cfg.kycWorkflowId;
        const basePortalUrl = runKyb ? cfg.kybUrl : cfg.kycUrl;
        const vendorSessionUid = `${runKyb ? "kyb" : "kyc"}_${authUid}_${Date.now()}`;
        const fallbackUri = new URL(basePortalUrl);
        fallbackUri.searchParams.set("vendor_data", vendorSessionUid);
        let selectedUrl = fallbackUri.toString();
        let actualSessionId = "";
        if (cfg.apiKey) {
            try {
                const response = await fetch("https://verification.didit.me/v3/session/", {
                    method: "POST",
                    headers: {
                        "x-api-key": cfg.apiKey,
                        "Content-Type": "application/json",
                    },
                    body: JSON.stringify({
                        vendor_data: vendorSessionUid,
                        ...(targetWorkflowId ? { workflow_id: targetWorkflowId } : {}),
                    }),
                });
                const sessionData = await response.json().catch(() => ({}));
                if (response.ok) {
                    if (sessionData.session_id)
                        actualSessionId = String(sessionData.session_id);
                    if (sessionData.url)
                        selectedUrl = String(sessionData.url);
                    else if (sessionData.session_url)
                        selectedUrl = String(sessionData.session_url);
                }
                else {
                    logger.warn("Didit server session create non-2xx, falling back to hosted portal URL", {
                        status: response.status,
                        isKyb: runKyb,
                        workflowId: targetWorkflowId,
                        detail: sessionData?.detail || sessionData?.error || sessionData?.message || sessionData,
                    });
                }
            }
            catch (apiErr) {
                logger.warn("Didit server session create error, falling back to hosted portal URL:", apiErr);
            }
        }
        else {
            logger.warn("createDiditSession: No Didit API key configured (checked DIDIT_API_KEY env and Firestore didit_settings); falling back to static hosted portal URL", { isKyb: runKyb, basePortalUrl });
        }
        const sessionRefId = actualSessionId || vendorSessionUid;
        const updateData = {
            diditStatus: "In Progress",
            verificationStatus: "pending",
            diditVendorData: vendorSessionUid,
            diditVerified: false,
            updatedAt: FieldValue.serverTimestamp(),
        };
        if (runKyb) {
            updateData.diditBusinessSessionId = sessionRefId;
            updateData.kybStatus = "In Progress";
            updateData.kybSessionId = sessionRefId;
            updateData.kybVerified = false;
        }
        else {
            updateData.diditSessionId = sessionRefId;
            updateData.kycStatus = "In Progress";
            updateData.kycSessionId = sessionRefId;
            updateData.kycVerified = false;
        }
        if (driverSnap.exists) {
            await db.collection("drivers").doc(authUid).set(updateData, { merge: true });
        }
        if (userSnap.exists) {
            await db.collection("Users").doc(authUid).set(updateData, { merge: true });
        }
        return {
            url: selectedUrl,
            sessionId: sessionRefId,
            actualSessionId: actualSessionId || null,
            vendorData: vendorSessionUid,
            isKyb: runKyb,
        };
    }
    catch (error) {
        if (error instanceof https_1.HttpsError)
            throw error;
        logger.error("createDiditSession error:", error);
        throw new https_1.HttpsError("internal", "Unable to start verification session right now. Please try again.");
    }
});
// ================= SECURE SERVER-SIDE DIDIT VERIFICATION SYNC =================
exports.syncDiditVerification = (0, https_1.onCall)(async (request) => {
    try {
        const authUid = requireAuth(request);
        const { db, FieldValue } = getAdmin();
        const { isKyb: requestedKyb, expectedVendorSession: rawExpectedVendor, expectedSessionId: rawExpectedSessionId, } = request.data || {};
        const expectedVendorSession = typeof rawExpectedVendor === "string" ? rawExpectedVendor.trim() : "";
        const expectedSessionId = typeof rawExpectedSessionId === "string" ? rawExpectedSessionId.trim() : "";
        const driverRef = db.collection("drivers").doc(authUid);
        const userRef = db.collection("Users").doc(authUid);
        const [driverSnap, userSnap] = await Promise.all([driverRef.get(), userRef.get()]);
        const userData = userSnap.exists ? (userSnap.data() || {}) : {};
        const driverData = driverSnap.exists ? (driverSnap.data() || {}) : {};
        const currentData = driverSnap.exists ? { ...userData, ...driverData } : userData;
        const roleLower = String(currentData.role || "").toLowerCase();
        const isBusinessProfile = String(currentData.accountType || "").toLowerCase() === "business" ||
            roleLower === "business_driver" ||
            roleLower === "business_shipper";
        const isBusiness = typeof requestedKyb === "boolean" ? requestedKyb : isBusinessProfile;
        const hasTrackField = isBusiness
            ? (typeof currentData.kybVerified === "boolean" || Boolean(currentData.kybStatus))
            : (typeof currentData.kycVerified === "boolean" || Boolean(currentData.kycStatus));
        let foundApproved = false;
        if (!expectedVendorSession && !expectedSessionId) {
            if (hasTrackField) {
                foundApproved = isBusiness
                    ? (currentData.kybVerified === true || String(currentData.kybStatus || "").toLowerCase() === "approved")
                    : (currentData.kycVerified === true || String(currentData.kycStatus || "").toLowerCase() === "approved");
            }
            else {
                foundApproved =
                    currentData.diditVerified === true ||
                        String(currentData.diditStatus || "").toLowerCase() === "approved" ||
                        String(currentData.verificationStatus || "").toLowerCase() === "approved";
            }
        }
        let approvedSessionId = String(expectedSessionId ||
            (isBusiness
                ? (currentData.kybSessionId || currentData.diditBusinessSessionId || "")
                : (currentData.kycSessionId || currentData.diditSessionId || "")));
        let foundDeclined = false;
        let declinedSessionId = "";
        let declineReason = "";
        let decisionDetails = null;
        const cfg = await getDiditApiConfig();
        const targetWorkflow = isBusiness ? cfg.kybWorkflowId : cfg.kycWorkflowId;
        const matchesTrackVendor = (rawVendor, sessionWorkflow = "") => {
            const v = rawVendor.trim();
            if (!v)
                return false;
            if (expectedVendorSession && v === expectedVendorSession)
                return true;
            if (isBusiness) {
                if (v.startsWith(`kyb_${authUid}`))
                    return true;
                if (targetWorkflow &&
                    sessionWorkflow === targetWorkflow &&
                    (v === authUid || v.startsWith(`${authUid}_`)) &&
                    !v.startsWith("kyc_")) {
                    return true;
                }
                return false;
            }
            else {
                if (v.startsWith(`kyc_${authUid}`))
                    return true;
                if (targetWorkflow &&
                    sessionWorkflow === targetWorkflow &&
                    (v === authUid || v.startsWith(`${authUid}_`)) &&
                    !v.startsWith("kyb_")) {
                    return true;
                }
                if ((v === authUid || v.startsWith(`${authUid}_`)) &&
                    !v.startsWith("kyb_") &&
                    (!sessionWorkflow || sessionWorkflow !== cfg.kybWorkflowId)) {
                    return true;
                }
                return false;
            }
        };
        // 1. Query Didit server-side if not yet approved
        if (!foundApproved && cfg.apiKey) {
            const candidateSessionId = approvedSessionId;
            if (candidateSessionId && candidateSessionId.includes("-")) {
                try {
                    const resp = await fetch(`https://verification.didit.me/v3/session/${encodeURIComponent(candidateSessionId)}/decision/`, {
                        method: "GET",
                        headers: { "x-api-key": cfg.apiKey, "Content-Type": "application/json" },
                    });
                    if (resp.ok) {
                        const dec = await resp.json().catch(() => null);
                        const decVendor = String(dec?.vendor_data || "");
                        const decWorkflow = String(dec?.workflow_id || dec?.workflowId || "");
                        if (dec && (!decVendor || matchesTrackVendor(decVendor, decWorkflow))) {
                            const statusLower = String(dec.status || "").toLowerCase();
                            if (statusLower === "approved") {
                                foundApproved = true;
                                decisionDetails = dec;
                            }
                            else if (statusLower === "declined" || statusLower === "rejected" || statusLower === "failed") {
                                foundDeclined = true;
                                declinedSessionId = candidateSessionId;
                                decisionDetails = dec;
                                declineReason = extractDecisionWarnings(dec);
                            }
                        }
                    }
                }
                catch (err) {
                    logger.warn("syncDiditVerification direct decision check failed:", err);
                }
            }
            if (!foundApproved && !foundDeclined) {
                const kinds = isBusiness ? ["business", "user"] : ["user", "business"];
                for (const kind of kinds) {
                    if (foundApproved || foundDeclined)
                        break;
                    try {
                        const uri = `https://verification.didit.me/v3/sessions/?page_size=50&session_kind=${kind}&vendor_data=${encodeURIComponent(authUid)}`;
                        const resp = await fetch(uri, {
                            method: "GET",
                            headers: { "x-api-key": cfg.apiKey, "Content-Type": "application/json" },
                        });
                        if (!resp.ok)
                            continue;
                        const json = await resp.json().catch(() => ({}));
                        const results = Array.isArray(json.results) ? json.results : [];
                        for (const s of results) {
                            const sVendor = String(s.vendor_data || "");
                            const sWorkflow = String(s.workflow_id || s.workflowId || "");
                            const sStatus = String(s.status || s.kyb_status || "").toLowerCase();
                            if (!matchesTrackVendor(sVendor, sWorkflow))
                                continue;
                            if (sStatus === "approved") {
                                foundApproved = true;
                                approvedSessionId = String(s.session_id || approvedSessionId);
                                break;
                            }
                            else if (sStatus === "declined" || sStatus === "rejected" || sStatus === "failed") {
                                foundDeclined = true;
                                declinedSessionId = String(s.session_id || "");
                                break;
                            }
                        }
                    }
                    catch (_) { }
                }
            }
        }
        // 2. Fallback: server-side check of DiditWebhookEvents & DiditWebhookLogs strictly for authUid & track
        if (!foundApproved && !foundDeclined) {
            try {
                const eventsSnap = await db
                    .collection("DiditWebhookEvents")
                    .orderBy("processedAt", "desc")
                    .limit(50)
                    .get();
                for (const doc of eventsSnap.docs) {
                    const evData = doc.data() || {};
                    const evVendor = String(evData.vendorData || evData.vendor_data || "");
                    if (!matchesTrackVendor(evVendor))
                        continue;
                    const evStatus = String(evData.status || "").toLowerCase();
                    if (evStatus === "approved") {
                        foundApproved = true;
                        if (evData.sessionId)
                            approvedSessionId = String(evData.sessionId);
                        break;
                    }
                    else if (evStatus === "declined" || evStatus === "rejected" || evStatus === "failed") {
                        foundDeclined = true;
                        if (evData.sessionId)
                            declinedSessionId = String(evData.sessionId);
                        break;
                    }
                }
            }
            catch (_) { }
        }
        if (!foundApproved && !foundDeclined) {
            try {
                const logsSnap = await db
                    .collection("DiditWebhookLogs")
                    .orderBy("receivedAt", "desc")
                    .limit(50)
                    .get();
                for (const doc of logsSnap.docs) {
                    const logData = doc.data() || {};
                    const payload = (logData.payload && typeof logData.payload === "object") ? logData.payload : {};
                    const logVendor = String(logData.vendorData || logData.vendor_data || payload.vendor_data || payload.vendorData || "");
                    if (!matchesTrackVendor(logVendor))
                        continue;
                    const logStatus = String(logData.status || payload.status || "").toLowerCase();
                    if (logStatus === "approved") {
                        foundApproved = true;
                        if (logData.sessionId)
                            approvedSessionId = String(logData.sessionId);
                        break;
                    }
                    else if (logStatus === "declined" || logStatus === "rejected" || logStatus === "failed") {
                        foundDeclined = true;
                        if (logData.sessionId)
                            declinedSessionId = String(logData.sessionId);
                        if (payload.decision && typeof payload.decision === "object") {
                            decisionDetails = payload.decision;
                            declineReason = extractDecisionWarnings(payload.decision, payload);
                        }
                        break;
                    }
                }
            }
            catch (_) { }
        }
        let flaggedDuplicate = Boolean(currentData.fraudFlag);
        // 3. Authoritatively persist approval or decline via Admin SDK + run duplicate identity fraud check
        if (foundApproved) {
            if (!decisionDetails && cfg.apiKey && approvedSessionId && approvedSessionId.includes("-")) {
                try {
                    const resp = await fetch(`https://verification.didit.me/v3/session/${encodeURIComponent(approvedSessionId)}/decision/`, {
                        method: "GET",
                        headers: { "x-api-key": cfg.apiKey, "Content-Type": "application/json" },
                    });
                    if (resp.ok) {
                        decisionDetails = await resp.json().catch(() => null);
                    }
                }
                catch (_) { }
            }
            const updateApproved = {
                diditStatus: "Approved",
                diditVerified: true,
                isVerified: true,
                verificationStatus: "approved",
                verification_status: "approved",
                verifiedAt: currentData.verifiedAt || new Date().toISOString(),
                rejectionReason: "",
                updatedAt: FieldValue.serverTimestamp(),
            };
            if (isBusiness) {
                updateApproved.kybStatus = "Approved";
                updateApproved.kybVerified = true;
                if (approvedSessionId) {
                    updateApproved.diditBusinessSessionId = approvedSessionId;
                    updateApproved.kybSessionId = approvedSessionId;
                }
                if (currentData.kybAdminApprovalStatus !== "approved") {
                    updateApproved.kybAdminApprovalStatus = "pending";
                }
            }
            else {
                updateApproved.kycStatus = "Approved";
                updateApproved.kycVerified = true;
                if (approvedSessionId) {
                    updateApproved.diditSessionId = approvedSessionId;
                    updateApproved.kycSessionId = approvedSessionId;
                }
                if (currentData.kycAdminApprovalStatus !== "approved") {
                    updateApproved.kycAdminApprovalStatus = "pending";
                }
            }
            if (currentData.adminApprovalStatus !== "approved") {
                updateApproved.adminApprovalStatus = "pending";
                updateApproved.adminApproved = false;
            }
            if (decisionDetails?.registry_checks?.[0]?.company) {
                const comp = decisionDetails.registry_checks[0].company;
                if (comp.company_name)
                    updateApproved.companyName = comp.company_name;
                if (comp.registration_number)
                    updateApproved.businessRegistrationNumber = comp.registration_number;
                if (comp.tax_number)
                    updateApproved.taxNumber = comp.tax_number;
                if (comp.registered_address)
                    updateApproved.businessAddress = comp.registered_address;
            }
            const fraudResult = await recordAndCheckVerifiedIdentity({
                uid: authUid,
                decision: decisionDetails,
                currentData,
                updates: updateApproved,
            });
            if (fraudResult.flagged)
                flaggedDuplicate = true;
            if (driverSnap.exists)
                await driverRef.set(updateApproved, { merge: true });
            if (userSnap.exists)
                await userRef.set(updateApproved, { merge: true });
        }
        else if (foundDeclined) {
            if (!decisionDetails && cfg.apiKey && declinedSessionId && declinedSessionId.includes("-")) {
                try {
                    const resp = await fetch(`https://verification.didit.me/v3/session/${encodeURIComponent(declinedSessionId)}/decision/`, {
                        method: "GET",
                        headers: { "x-api-key": cfg.apiKey, "Content-Type": "application/json" },
                    });
                    if (resp.ok) {
                        decisionDetails = await resp.json().catch(() => null);
                    }
                }
                catch (_) { }
            }
            const finalReason = declineReason ||
                extractDecisionWarnings(decisionDetails) ||
                "Verification declined by Didit automated checks.";
            const updateDeclined = {
                diditStatus: "Declined",
                diditVerified: false,
                verificationStatus: "declined",
                verification_status: "declined",
                rejectionReason: finalReason,
                updatedAt: FieldValue.serverTimestamp(),
            };
            if (isBusiness) {
                updateDeclined.kybStatus = "Declined";
                updateDeclined.kybVerified = false;
                updateDeclined.kybAdminRejectionReason = finalReason;
                if (declinedSessionId) {
                    updateDeclined.diditBusinessSessionId = declinedSessionId;
                    updateDeclined.kybSessionId = declinedSessionId;
                }
            }
            else {
                updateDeclined.kycStatus = "Declined";
                updateDeclined.kycVerified = false;
                updateDeclined.kycAdminRejectionReason = finalReason;
                if (declinedSessionId) {
                    updateDeclined.diditSessionId = declinedSessionId;
                    updateDeclined.kycSessionId = declinedSessionId;
                }
            }
            if (driverSnap.exists)
                await driverRef.set(updateDeclined, { merge: true });
            if (userSnap.exists)
                await userRef.set(updateDeclined, { merge: true });
        }
        const finalSnap = userSnap.exists ? await userRef.get() : await driverRef.get();
        const finalData = finalSnap.exists ? (finalSnap.data() || {}) : currentData;
        return {
            diditStatus: String(finalData.diditStatus || "Not Started"),
            verificationStatus: String(finalData.verificationStatus || "unverified"),
            diditVerified: Boolean(finalData.diditVerified),
            adminApprovalStatus: String(finalData.adminApprovalStatus || "pending"),
            rejectionReason: String(finalData.rejectionReason || ""),
            flaggedDuplicate,
            isKyb: isBusiness,
        };
    }
    catch (error) {
        if (error instanceof https_1.HttpsError)
            throw error;
        logger.error("syncDiditVerification error:", error);
        throw new https_1.HttpsError("internal", "Unable to sync verification status right now. Please try again.");
    }
});
// ================= SECURE SERVER-SIDE DIDIT TRACK RESET =================
exports.resetDiditVerification = (0, https_1.onCall)(async (request) => {
    try {
        const authUid = requireAuth(request);
        const { db, FieldValue } = getAdmin();
        const { isKyb: requestedKyb } = request.data || {};
        const driverRef = db.collection("drivers").doc(authUid);
        const userRef = db.collection("Users").doc(authUid);
        const [driverSnap, userSnap] = await Promise.all([driverRef.get(), userRef.get()]);
        const userData = userSnap.exists ? (userSnap.data() || {}) : {};
        const driverData = driverSnap.exists ? (driverSnap.data() || {}) : {};
        const currentData = driverSnap.exists ? { ...userData, ...driverData } : userData;
        const roleLower = String(currentData.role || "").toLowerCase();
        const isBusinessProfile = String(currentData.accountType || "").toLowerCase() === "business" ||
            roleLower === "business_driver" ||
            roleLower === "business_shipper";
        const isBusiness = typeof requestedKyb === "boolean" ? requestedKyb : isBusinessProfile;
        const resetPayload = {
            diditStatus: "Not Started",
            diditVerified: false,
            isVerified: false,
            verificationStatus: "pending",
            verification_status: "pending",
            adminApprovalStatus: "pending",
            adminApproved: false,
            rejectionReason: "",
            updatedAt: FieldValue.serverTimestamp(),
        };
        if (isBusiness) {
            resetPayload.kybStatus = "Not Started";
            resetPayload.kybVerified = false;
            resetPayload.kybSessionId = "";
            resetPayload.diditBusinessSessionId = "";
            resetPayload.kybAdminApprovalStatus = "pending";
            resetPayload.kybAdminApproved = false;
        }
        else {
            resetPayload.kycStatus = "Not Started";
            resetPayload.kycVerified = false;
            resetPayload.kycSessionId = "";
            resetPayload.diditSessionId = "";
            resetPayload.kycAdminApprovalStatus = "pending";
            resetPayload.kycAdminApproved = false;
        }
        if (driverSnap.exists)
            await driverRef.set(resetPayload, { merge: true });
        if (userSnap.exists)
            await userRef.set(resetPayload, { merge: true });
        return {
            status: "reset",
            isKyb: isBusiness,
        };
    }
    catch (error) {
        if (error instanceof https_1.HttpsError)
            throw error;
        logger.error("resetDiditVerification error:", error);
        throw new https_1.HttpsError("internal", "Unable to reset verification status right now. Please try again.");
    }
});
// ================= SECURE RATE-LIMITED COMPANY DRIVER LOGIN (CUSTOM TOKEN) =================
exports.companyDriverLogin = (0, https_1.onCall)(async (request) => {
    try {
        const { db, auth, FieldValue } = getAdmin();
        const rawPhone = String(request.data?.phone || "").trim();
        const rawPin = String(request.data?.pin || "").trim();
        if (!rawPhone || !rawPin) {
            throw new https_1.HttpsError("invalid-argument", "Phone number and PIN are required.");
        }
        if (rawPin.length < 4 || rawPin.length > 6 || !/^\d+$/.test(rawPin)) {
            throw new https_1.HttpsError("invalid-argument", "PIN must be 4 to 6 digits.");
        }
        const inputPhone = rawPhone.replace(/[\s\-()]/g, "");
        const candidates = new Set([inputPhone]);
        if (inputPhone.startsWith("0")) {
            candidates.add(`+233${inputPhone.substring(1)}`);
            candidates.add(`233${inputPhone.substring(1)}`);
        }
        else if (inputPhone.startsWith("+233")) {
            candidates.add(`0${inputPhone.substring(4)}`);
            candidates.add(inputPhone.substring(1));
        }
        else if (inputPhone.startsWith("233")) {
            candidates.add(`0${inputPhone.substring(3)}`);
            candidates.add(`+${inputPhone}`);
        }
        const last9Input = inputPhone.length >= 9 ? inputPhone.substring(inputPhone.length - 9) : inputPhone;
        // 1. Locate fleet driver doc server-side (works under strict Firestore rules)
        let matchedDoc = null;
        for (const phoneCandidate of candidates) {
            const snap = await db
                .collectionGroup("fleet_drivers")
                .where("phoneNumber", "==", phoneCandidate)
                .limit(1)
                .get();
            if (!snap.empty) {
                matchedDoc = snap.docs[0];
                break;
            }
        }
        if (!matchedDoc) {
            const allDrivers = await db.collectionGroup("fleet_drivers").get();
            for (const doc of allDrivers.docs) {
                const storedPhone = String(doc.data().phoneNumber || "").replace(/[\s\-()]/g, "");
                const last9Stored = storedPhone.length >= 9 ? storedPhone.substring(storedPhone.length - 9) : storedPhone;
                if (storedPhone && (candidates.has(storedPhone) || (last9Input.length >= 9 && last9Stored === last9Input))) {
                    matchedDoc = doc;
                    break;
                }
            }
        }
        if (!matchedDoc) {
            throw new https_1.HttpsError("not-found", "No fleet driver profile was found with this phone number. Please contact your company fleet manager.");
        }
        const driverId = matchedDoc.id;
        const data = matchedDoc.data() || {};
        const companyId = String(data.companyId || matchedDoc.ref.parent.parent?.id || "").trim();
        if (!companyId) {
            throw new https_1.HttpsError("permission-denied", "This driver profile is not linked to a corporate fleet company. Please contact your fleet manager.");
        }
        // 2. Server-side brute-force lockout protection (max 5 failed attempts -> 15-minute cooldown)
        const lockRef = db.collection("security_login_attempts").doc(`fleet_${driverId}`);
        const lockSnap = await lockRef.get();
        const lockData = lockSnap.exists ? lockSnap.data() || {} : {};
        const lockedUntilMs = Number(lockData.lockedUntilMs || 0);
        const nowMs = Date.now();
        if (lockedUntilMs > nowMs) {
            const minsLeft = Math.max(1, Math.ceil((lockedUntilMs - nowMs) / 60000));
            throw new https_1.HttpsError("resource-exhausted", `Too many incorrect PIN attempts. Please wait ${minsLeft} minute(s) before trying again.`);
        }
        // 3. Verify PIN using constant-time comparison (supports scrypt hash & auto-upgrades legacy plaintext PINs)
        const storedHash = String(data.pinHash || "");
        const storedPlain = String(data.pin || data.accessPin || "");
        const pinCheck = verifyStoredPin(rawPin, storedHash, storedPlain);
        if (!pinCheck.valid) {
            const nextAttempts = Number(lockData.failedAttempts || 0) + 1;
            const shouldLock = nextAttempts >= 5;
            await lockRef.set({
                failedAttempts: shouldLock ? 0 : nextAttempts,
                lockedUntilMs: shouldLock ? nowMs + 15 * 60 * 1000 : 0,
                lastAttemptAt: FieldValue.serverTimestamp(),
            }, { merge: true });
            throw new https_1.HttpsError("permission-denied", shouldLock
                ? "Too many incorrect PIN attempts. Login is temporarily locked for 15 minutes."
                : "Incorrect PIN. Please enter the 4-6 digit passcode given by your company fleet manager.");
        }
        // Reset lockout counter on valid PIN
        if (lockSnap.exists) {
            await lockRef.delete().catch(() => { });
        }
        // Auto-upgrade legacy plaintext PIN to salted scrypt hash
        if (pinCheck.needsUpgrade) {
            try {
                await matchedDoc.ref.set({ pinHash: createScryptPinHash(rawPin) }, { merge: true });
            }
            catch (_) { }
        }
        // 4. Validate driver status and active parent corporate fleet company
        const driverStatus = String(data.status || "").trim().toLowerCase();
        if (["suspended", "blocked", "disabled", "inactive"].includes(driverStatus)) {
            throw new https_1.HttpsError("permission-denied", "Your company driver access has been disabled by your fleet manager.");
        }
        const compSnap = await db.collection("drivers").doc(companyId).get();
        const compData = compSnap.exists ? compSnap.data() || {} : null;
        if (!compData || compData.deletionRequested === true) {
            throw new https_1.HttpsError("permission-denied", "Your fleet company account is no longer active. Please contact your fleet manager.");
        }
        const compRole = String(compData.role || "").trim().toLowerCase();
        const compAccountType = String(compData.accountType || "").trim().toLowerCase();
        const compStatus = String(compData.status || "").trim().toLowerCase();
        if (compAccountType !== "business" && compRole !== "business_driver") {
            throw new https_1.HttpsError("permission-denied", "This driver profile is not linked to a valid corporate fleet company.");
        }
        if (["suspended", "blocked", "disabled"].includes(compStatus)) {
            throw new https_1.HttpsError("permission-denied", "Your fleet company account is currently suspended. Please contact your fleet manager.");
        }
        // 5. Mint a signed Firebase Auth Custom Token with company claims (no hardcoded password!)
        const customUid = `fleet_${driverId}`;
        logger.info("companyDriverLogin: minting custom token", { driverId, companyId, customUid });
        const customToken = await auth.createCustomToken(customUid, {
            role: "company_driver",
            companyId,
            fleetDriverId: driverId,
        });
        const companyName = String(compData.companyName || compData.fullName || "Fleet Company");
        const companyPhone = String(compData.phoneNumber || compData.phone || "");
        logger.info("companyDriverLogin: success", { driverId, companyId });
        return {
            customToken,
            driver: {
                id: driverId,
                fullName: String(data.fullName || "Fleet Driver"),
                phoneNumber: String(data.phoneNumber || inputPhone),
                assignedTruckPlate: String(data.assignedTruckPlate || ""),
                assignedTruckId: String(data.assignedTruckId || ""),
                licenseNumber: String(data.licenseNumber || ""),
                currentBookingId: String(data.currentBookingId || ""),
            },
            company: {
                id: companyId,
                name: companyName,
                phone: companyPhone,
            },
        };
    }
    catch (error) {
        if (error instanceof https_1.HttpsError)
            throw error;
        logger.error("companyDriverLogin error:", {
            code: error?.code || error?.errorInfo?.code,
            message: error?.message,
            stack: error?.stack,
        });
        throw new https_1.HttpsError("internal", "Unable to sign in right now. Please try again.");
    }
});
//# sourceMappingURL=index.js.map