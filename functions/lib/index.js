"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.diditWebhook = exports.paystackWebhook = exports.chargeMobileMoney = exports.submitMoMoOtp = exports.submitPaystackOtp = exports.chargeWithAuthorization = exports.verifyPaystackPayment = exports.initializePayment = void 0;
const https_1 = require("firebase-functions/v2/https");
const v2_1 = require("firebase-functions/v2");
const logger = require("firebase-functions/logger");
const crypto = require("crypto");
(0, v2_1.setGlobalOptions)({ maxInstances: 10 });
function getAdmin() {
    const adminApp = require("firebase-admin/app");
    if (adminApp.getApps().length === 0) {
        adminApp.initializeApp();
    }
    const { getFirestore, FieldValue } = require("firebase-admin/firestore");
    const { getMessaging } = require("firebase-admin/messaging");
    return {
        db: getFirestore(),
        messaging: getMessaging(),
        FieldValue,
    };
}
const SETTINGS_DOC_PATH = "Settings/GLOBAL_SETTINGS";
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
// ================= INITIALIZE PAYMENT =================
exports.initializePayment = (0, https_1.onCall)(async (request) => {
    try {
        const { email, amount, callback_url, metadata } = request.data || {};
        const userId = request.auth?.uid || metadata?.userId || metadata?.driverId;
        if (!userId) {
            throw new https_1.HttpsError("unauthenticated", "User not authenticated");
        }
        if (!email || !amount) {
            throw new https_1.HttpsError("invalid-argument", "Missing required fields (email, amount)");
        }
        const { secretKey, publicKey } = await getPaystackKeys();
        const responseData = await paystackPost("/transaction/initialize", secretKey, {
            email,
            amount: Math.round(Number(amount) * 100),
            currency: "GHS",
            callback_url: callback_url || "https://availprime.com/paystack-redirect",
            metadata: {
                userId: userId,
                driverId: userId,
                ...(metadata || {}),
            },
        });
        return {
            authorization_url: responseData.data.authorization_url,
            access_code: responseData.data.access_code,
            reference: responseData.data.reference,
            publicKey: publicKey,
        };
    }
    catch (error) {
        logger.error("INIT ERROR:", error.responseData || error.message);
        throw new https_1.HttpsError("internal", error.responseData?.message || error.message || "Failed to initialize payment");
    }
});
// ================= VERIFY PAYMENT =================
exports.verifyPaystackPayment = (0, https_1.onCall)(async (request) => {
    try {
        const { reference, userId, usdAmount, phone, network, type } = request.data || {};
        const effectiveUserId = userId || request.auth?.uid;
        if (!reference || !effectiveUserId) {
            throw new https_1.HttpsError("invalid-argument", "Missing reference or userId");
        }
        const { db, FieldValue } = getAdmin();
        const secretKey = await getPaystackSecretKey();
        const paymentRef = db.collection("Payments").doc(reference);
        const existingDoc = await paymentRef.get();
        if (existingDoc.exists && existingDoc.data()?.status === "success") {
            const existingData = existingDoc.data() || {};
            if (type === "commission_settlement" || existingData.type === "commission_settlement") {
                await settleDriverCommissionInFirestore({
                    driverId: effectiveUserId,
                    reference,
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
                reference,
                amount: existingData.amount || 0,
            };
        }
        const responseData = await paystackGet(`/transaction/verify/${encodeURIComponent(reference)}`, secretKey);
        const paymentData = responseData?.data;
        if (!paymentData) {
            return { success: false, isPending: false, message: "Transaction data not found" };
        }
        // Convert amount back from Pesewas/Kobo to normal currency
        const normalAmount = Number(paymentData.amount || 0) / 100;
        const meta = paymentData.metadata || {};
        const isCommission = type === "commission_settlement" ||
            meta.type === "commission_settlement";
        const resolvedUsdAmount = Number(usdAmount || meta.usdAmount || 0);
        const resolvedPhone = phone || meta.phone || paymentData.authorization?.mobile_money_number || "";
        const resolvedNetwork = network || meta.network || paymentData.authorization?.bank || "Mobile Money";
        if (paymentData.status === "success") {
            await paymentRef.set({
                userId: effectiveUserId,
                reference,
                amount: normalAmount,
                usdAmount: resolvedUsdAmount,
                type: isCommission ? "commission_settlement" : (meta.type || "payment"),
                phone: resolvedPhone,
                network: resolvedNetwork,
                status: "success",
                channel: paymentData.channel || "",
                createdAt: FieldValue.serverTimestamp(),
            }, { merge: true });
            if (isCommission) {
                await settleDriverCommissionInFirestore({
                    driverId: effectiveUserId,
                    reference,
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
        logger.error("VERIFY ERROR:", error.responseData || error.message);
        throw new https_1.HttpsError("internal", error.responseData?.message || error.message);
    }
});
// ================= CHARGE WITH SAVED AUTHORIZATION =================
exports.chargeWithAuthorization = (0, https_1.onCall)(async (request) => {
    try {
        const { email, amount, authorization_code, metadata } = request.data || {};
        const secretKey = await getPaystackSecretKey();
        const responseData = await paystackPost("/transaction/charge_authorization", secretKey, {
            email,
            amount: Math.round(Number(amount) * 100),
            authorization_code,
            currency: "GHS",
            metadata: metadata || {},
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
        throw new https_1.HttpsError("internal", error.responseData?.message || error.message);
    }
});
// ================= SUBMIT PAYSTACK OTP (CARD) =================
exports.submitPaystackOtp = (0, https_1.onCall)(async (request) => {
    try {
        const { otp, reference } = request.data || {};
        if (!otp || !reference) {
            throw new https_1.HttpsError("invalid-argument", "Missing OTP or reference");
        }
        const secretKey = await getPaystackSecretKey();
        const responseData = await paystackPost("/transaction/submit_otp", secretKey, {
            otp,
            reference,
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
        logger.error("OTP Submission Error:", error.responseData?.message || error.message);
        throw new https_1.HttpsError("internal", error.responseData?.message || "OTP verification failed");
    }
});
// ================= SUBMIT MOMO OTP =================
exports.submitMoMoOtp = (0, https_1.onCall)(async (request) => {
    try {
        const { otp, reference } = request.data || {};
        if (!otp || !reference) {
            throw new https_1.HttpsError("invalid-argument", "Missing OTP or reference");
        }
        const secretKey = await getPaystackSecretKey();
        const responseData = await paystackPost("/charge/submit_otp", secretKey, {
            otp,
            reference,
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
        logger.error("MoMo OTP Error:", error.responseData || error.message);
        throw new https_1.HttpsError("internal", error.responseData?.message || "OTP verification failed");
    }
});
// ================= CHARGE MOBILE MONEY =================
exports.chargeMobileMoney = (0, https_1.onCall)(async (request) => {
    try {
        const { email, amount, phone, network, metadata } = request.data || {};
        const userId = request.auth?.uid || metadata?.userId || metadata?.driverId;
        if (!email || !amount || !phone || !network) {
            throw new https_1.HttpsError("invalid-argument", "Missing required fields (email, amount, phone, network)");
        }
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
        const chargePayload = (phoneToUse) => ({
            email,
            amount: Math.round(Number(amount) * 100),
            currency: "GHS",
            mobile_money: {
                phone: phoneToUse,
                provider,
            },
            metadata: {
                userId: userId || "",
                driverId: userId || "",
                phone: localPhone,
                network,
                ...(metadata || {}),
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
        const signature = req.headers["x-paystack-signature"];
        if (hash !== signature) {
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
            const userId = paymentData.metadata?.driverId ||
                paymentData.metadata?.userId ||
                paymentData.metadata?.user_id ||
                null;
            if (!userId) {
                logger.warn("❌ No userId/driverId in webhook metadata");
                res.status(200).send("No userId");
                return;
            }
            const paymentRef = db.collection("Payments").doc(reference);
            const existingDoc = await paymentRef.get();
            const normalAmount = Number(paymentData.amount || 0) / 100;
            const meta = paymentData.metadata || {};
            if (!existingDoc.exists) {
                await paymentRef.set({
                    userId,
                    reference,
                    amount: normalAmount,
                    usdAmount: Number(meta.usdAmount || 0),
                    type: meta.type || "payment",
                    phone: meta.phone || "",
                    network: meta.network || "",
                    status: "success",
                    createdAt: FieldValue.serverTimestamp(),
                });
            }
            if (meta.type === "commission_settlement" || meta.driverId) {
                await settleDriverCommissionInFirestore({
                    driverId: meta.driverId || userId,
                    reference,
                    usdAmount: Number(meta.usdAmount || 0),
                    ghsAmount: normalAmount,
                    phone: meta.phone || paymentData.authorization?.mobile_money_number || "",
                    network: meta.network || paymentData.authorization?.bank || "Mobile Money",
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
            await targetDocRef.update(updates);
            logger.info(`Successfully updated document ${targetDocRef.path} with Didit status: ${statusStr}`);
            // Ensure both Users and drivers collections stay synchronized for driver accounts
            const docId = cleanUid || targetDocRef.id;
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
//# sourceMappingURL=index.js.map