#include "NeteaseCrypto.h"

#include <QCryptographicHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QMessageAuthenticationCode>
#include <QUrl>
#include <algorithm>
#include <memory>

#include <openssl/bio.h>
#include <openssl/evp.h>
#include <openssl/pem.h>
#include <openssl/rand.h>
#include <openssl/rsa.h>
#include <zlib.h>

namespace MusicProviders::Netease {
namespace {

constexpr char kIv[] = "0102030405060708";
constexpr char kPresetKey[] = "0CoJUm6Qyw8W8jud";
constexpr char kEapiKey[] = "e82ckenh8dichen8";
constexpr char kBase62[] = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
constexpr char kPublicKeyPem[] =
    "-----BEGIN PUBLIC KEY-----\n"
    "MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDgtQn2JZ34ZC28NWYpAUd98iZ3\n"
    "7BUrX/aKzmFbt7clFSs6sXqHauqKWqdtLkF2KexO40H1YTX8z2lSgBBOAxLsvakl\n"
    "V8k4cBFK9snQXE9/DDaFt6Rr7iVZMldczhC0JNgTz+SHXT6CBHuX3e9SdB1Ua44o\n"
    "ncaTWz7OBGLbCiK45wIDAQAB\n"
    "-----END PUBLIC KEY-----";
constexpr char kXeapiStaticKeyHex[] =
    "ab1d5a430f6bb04a3f01e81ddd72bd916d5ce591248ac128714806d7f8fb1b84";
constexpr char kXeapiSignKey[] =
    "mUHCwVNWJbunMqAHf5MImuirT6plvs6VSFW62MGHstFQxhBGdEoIhLItH3djc4+FB/OKty3+lL2rGeoFBpVe5g==";
constexpr qsizetype kMaxGunzipBytes = 16 * 1024 * 1024;

using CipherCtxPtr = std::unique_ptr<EVP_CIPHER_CTX, decltype(&EVP_CIPHER_CTX_free)>;
using BioPtr = std::unique_ptr<BIO, decltype(&BIO_free)>;
using PkeyPtr = std::unique_ptr<EVP_PKEY, decltype(&EVP_PKEY_free)>;
using PkeyCtxPtr = std::unique_ptr<EVP_PKEY_CTX, decltype(&EVP_PKEY_CTX_free)>;

const EVP_CIPHER *evpCipher(AesMode mode) {
    switch (mode) {
    case AesMode::Cbc128: return EVP_aes_128_cbc();
    case AesMode::Ecb128: return EVP_aes_128_ecb();
    case AesMode::Ecb192: return EVP_aes_192_ecb();
    case AesMode::Ecb256: return EVP_aes_256_ecb();
    }
    return nullptr;
}

QByteArray encodeFormComponent(const QString &value) {
    // Match WHATWG URLSearchParams: unencoded set is [A-Za-z0-9-._*], space -> '+', '~' -> '%7E'.
    QByteArray encoded = QUrl::toPercentEncoding(value, "-_.*");
    encoded.replace("~", "%7E");
    encoded.replace("%20", "+");
    return encoded;
}

QByteArray jsonStringLiteral(const QString &value) {
    const QJsonDocument doc(QJsonArray{value});
    const QByteArray arr = doc.toJson(QJsonDocument::Compact);
    // Strip leading '[' and trailing ']'.
    return arr.mid(1, arr.size() - 2);
}

QByteArray deriveX25519AesKey(const QByteArray &sharedSecret, const QByteArray &ephemeralPublicKey) {
    const QByteArray zeroSalt(32, '\0');
    const QByteArray ikm = sharedSecret.isEmpty() ? zeroSalt : sharedSecret;
    const QByteArray prk = QMessageAuthenticationCode::hash(ikm, zeroSalt, QCryptographicHash::Sha256);
    QByteArray info = ephemeralPublicKey;
    info.append('\x01');
    return QMessageAuthenticationCode::hash(info, prk, QCryptographicHash::Sha256).left(16);
}

QByteArray midTransform(const QByteArray &ciphertext, const QByteArray &random16) {
    QByteArray xored(ciphertext.size(), '\0');
    for (qsizetype i = 0; i < ciphertext.size(); ++i) {
        xored[i] = static_cast<char>(static_cast<unsigned char>(ciphertext[i])
                                     ^ static_cast<unsigned char>(random16[i & 0x0f]));
    }
    const qsizetype rot = xored.isEmpty()
        ? 0
        : (static_cast<unsigned char>(random16[0]) & 0x0f) % xored.size();
    QByteArray out;
    out.reserve(random16.size() + xored.size());
    out.append(random16);
    out.append(xored.mid(rot));
    out.append(xored.left(rot));
    return out;
}

QByteArray encryptXeapiS(const QByteArray &dynamicKey, const XeapiPublicKey &pubState,
                         const QString &os, const XeapiTestOverrides *overrides) {
    const QByteArray peerRaw = QByteArray::fromBase64(pubState.publicKey.toLatin1());
    if (peerRaw.size() != 32) return {};

    PkeyPtr peerKey(EVP_PKEY_new_raw_public_key(
        EVP_PKEY_X25519, nullptr,
        reinterpret_cast<const unsigned char *>(peerRaw.constData()),
        static_cast<size_t>(peerRaw.size())), &EVP_PKEY_free);
    if (!peerKey) return {};

    PkeyPtr ephemeralKey(nullptr, &EVP_PKEY_free);
    if (overrides && overrides->ephemeralPrivKey.size() == 32) {
        ephemeralKey.reset(EVP_PKEY_new_raw_private_key(
            EVP_PKEY_X25519, nullptr,
            reinterpret_cast<const unsigned char *>(overrides->ephemeralPrivKey.constData()),
            static_cast<size_t>(overrides->ephemeralPrivKey.size())));
    } else {
        PkeyCtxPtr kctx(EVP_PKEY_CTX_new_id(EVP_PKEY_X25519, nullptr), &EVP_PKEY_CTX_free);
        EVP_PKEY *rawKey = nullptr;
        if (kctx && EVP_PKEY_keygen_init(kctx.get()) == 1 && EVP_PKEY_keygen(kctx.get(), &rawKey) == 1) {
            ephemeralKey.reset(rawKey);
        }
    }
    if (!ephemeralKey) return {};

    size_t pubLen = 32;
    QByteArray ephemeralRaw(32, '\0');
    if (EVP_PKEY_get_raw_public_key(ephemeralKey.get(),
            reinterpret_cast<unsigned char *>(ephemeralRaw.data()), &pubLen) != 1 || pubLen != 32) {
        return {};
    }

    PkeyCtxPtr dctx(EVP_PKEY_CTX_new(ephemeralKey.get(), nullptr), &EVP_PKEY_CTX_free);
    if (!dctx || EVP_PKEY_derive_init(dctx.get()) != 1
        || EVP_PKEY_derive_set_peer(dctx.get(), peerKey.get()) != 1) {
        return {};
    }
    size_t secretLen = 0;
    if (EVP_PKEY_derive(dctx.get(), nullptr, &secretLen) != 1) return {};
    QByteArray sharedSecret(static_cast<qsizetype>(secretLen), '\0');
    if (EVP_PKEY_derive(dctx.get(),
            reinterpret_cast<unsigned char *>(sharedSecret.data()), &secretLen) != 1) {
        return {};
    }
    sharedSecret.resize(static_cast<qsizetype>(secretLen));

    const QByteArray aesKey = deriveX25519AesKey(sharedSecret, ephemeralRaw);
    const QByteArray iv = (overrides && overrides->gcmIv.size() == 12)
        ? overrides->gcmIv : randomBytes(12);
    const QByteArray plaintext = dynamicKey.toBase64() + '|' + os.toUtf8() + '|' + pubState.sk.toUtf8();

    CipherCtxPtr cctx(EVP_CIPHER_CTX_new(), &EVP_CIPHER_CTX_free);
    if (!cctx) return {};
    if (EVP_EncryptInit_ex(cctx.get(), EVP_aes_128_gcm(), nullptr, nullptr, nullptr) != 1
        || EVP_CIPHER_CTX_ctrl(cctx.get(), EVP_CTRL_GCM_SET_IVLEN, static_cast<int>(iv.size()), nullptr) != 1
        || EVP_EncryptInit_ex(cctx.get(), nullptr, nullptr,
                reinterpret_cast<const unsigned char *>(aesKey.constData()),
                reinterpret_cast<const unsigned char *>(iv.constData())) != 1) {
        return {};
    }

    QByteArray ciphertext(plaintext.size() + 16, '\0');
    int outLen = 0;
    int totalLen = 0;
    if (!plaintext.isEmpty()) {
        if (EVP_EncryptUpdate(cctx.get(),
                reinterpret_cast<unsigned char *>(ciphertext.data()), &outLen,
                reinterpret_cast<const unsigned char *>(plaintext.constData()),
                static_cast<int>(plaintext.size())) != 1) {
            return {};
        }
        totalLen += outLen;
    }
    if (EVP_EncryptFinal_ex(cctx.get(),
            reinterpret_cast<unsigned char *>(ciphertext.data()) + totalLen, &outLen) != 1) {
        return {};
    }
    totalLen += outLen;
    ciphertext.resize(totalLen);

    QByteArray tag(16, '\0');
    if (EVP_CIPHER_CTX_ctrl(cctx.get(), EVP_CTRL_GCM_GET_TAG, 16, tag.data()) != 1) {
        return {};
    }

    QByteArray out;
    out.reserve(ephemeralRaw.size() + iv.size() + ciphertext.size() + tag.size());
    out.append(ephemeralRaw);
    out.append(iv);
    out.append(ciphertext);
    out.append(tag);
    return out;
}

} // namespace

const char *weapiIv() { return kIv; }
const char *weapiPresetKey() { return kPresetKey; }
const char *eapiKey() { return kEapiKey; }
const char *weapiPublicKeyPem() { return kPublicKeyPem; }
QByteArray xeapiStaticKey() { return QByteArray::fromHex(kXeapiStaticKeyHex); }

QByteArray randomBytes(int length) {
    if (length <= 0) return {};
    QByteArray buf(length, '\0');
    RAND_bytes(reinterpret_cast<unsigned char *>(buf.data()), length);
    return buf;
}

QByteArray randomBase62(int length) {
    if (length <= 0) return {};
    QByteArray out;
    out.reserve(length);
    unsigned char byte = 0;
    while (out.size() < length) {
        if (RAND_bytes(&byte, 1) != 1) break;
        // Rejection sampling eliminates modulo bias for 62 characters.
        if (byte >= 248) continue;
        out.append(kBase62[byte % 62]);
    }
    return out;
}

QByteArray formUrlEncode(const QList<QPair<QString, QString>> &pairs) {
    QByteArray out;
    for (qsizetype i = 0; i < pairs.size(); ++i) {
        if (i > 0) out.append('&');
        out.append(encodeFormComponent(pairs[i].first));
        out.append('=');
        out.append(encodeFormComponent(pairs[i].second));
    }
    return out;
}

QMap<QString, QString> parseCookies(const QString &cookieHeader) {
    QMap<QString, QString> cookies;
    if (cookieHeader.isEmpty()) return cookies;
    const auto parts = cookieHeader.split(';');
    for (const auto &part : parts) {
        const qsizetype eq = part.indexOf('=');
        if (eq <= 0) continue;
        const QString key = part.left(eq).trimmed();
        const QString val = part.mid(eq + 1).trimmed();
        if (!key.isEmpty()) cookies.insert(key, val);
    }
    return cookies;
}

QString formatCookies(const QMap<QString, QString> &cookies) {
    QStringList parts;
    parts.reserve(cookies.size());
    for (auto it = cookies.cbegin(); it != cookies.cend(); ++it) {
        parts.append(QString::fromLatin1(QUrl::toPercentEncoding(it.key()))
                     + QLatin1Char('=')
                     + QString::fromLatin1(QUrl::toPercentEncoding(it.value())));
    }
    return parts.join(QStringLiteral("; "));
}

QByteArray aesEncrypt(const QByteArray &plaintext, AesMode mode, const QByteArray &key, const QByteArray &iv) {
    const EVP_CIPHER *cipher = evpCipher(mode);
    if (!cipher) return {};
    const int expectedKey = EVP_CIPHER_key_length(cipher);
    const int expectedIv = EVP_CIPHER_iv_length(cipher);
    if (key.size() != expectedKey || (expectedIv > 0 && iv.size() != expectedIv)) return {};

    CipherCtxPtr ctx(EVP_CIPHER_CTX_new(), &EVP_CIPHER_CTX_free);
    if (!ctx) return {};
    if (EVP_EncryptInit_ex(ctx.get(), cipher, nullptr,
            reinterpret_cast<const unsigned char *>(key.constData()),
            expectedIv > 0 ? reinterpret_cast<const unsigned char *>(iv.constData()) : nullptr) != 1) {
        return {};
    }
    QByteArray out(plaintext.size() + EVP_CIPHER_block_size(cipher), '\0');
    int outLen = 0;
    int totalLen = 0;
    if (!plaintext.isEmpty()) {
        if (EVP_EncryptUpdate(ctx.get(),
                reinterpret_cast<unsigned char *>(out.data()), &outLen,
                reinterpret_cast<const unsigned char *>(plaintext.constData()),
                static_cast<int>(plaintext.size())) != 1) {
            return {};
        }
        totalLen += outLen;
    }
    if (EVP_EncryptFinal_ex(ctx.get(),
            reinterpret_cast<unsigned char *>(out.data()) + totalLen, &outLen) != 1) {
        return {};
    }
    totalLen += outLen;
    out.resize(totalLen);
    return out;
}

QByteArray aesDecrypt(const QByteArray &ciphertext, AesMode mode, const QByteArray &key, const QByteArray &iv) {
    const EVP_CIPHER *cipher = evpCipher(mode);
    if (!cipher) return {};
    const int expectedKey = EVP_CIPHER_key_length(cipher);
    const int expectedIv = EVP_CIPHER_iv_length(cipher);
    if (key.size() != expectedKey || (expectedIv > 0 && iv.size() != expectedIv)) return {};

    CipherCtxPtr ctx(EVP_CIPHER_CTX_new(), &EVP_CIPHER_CTX_free);
    if (!ctx) return {};
    if (EVP_DecryptInit_ex(ctx.get(), cipher, nullptr,
            reinterpret_cast<const unsigned char *>(key.constData()),
            expectedIv > 0 ? reinterpret_cast<const unsigned char *>(iv.constData()) : nullptr) != 1) {
        return {};
    }
    QByteArray out(ciphertext.size() + EVP_CIPHER_block_size(cipher), '\0');
    int outLen = 0;
    int totalLen = 0;
    if (!ciphertext.isEmpty()) {
        if (EVP_DecryptUpdate(ctx.get(),
                reinterpret_cast<unsigned char *>(out.data()), &outLen,
                reinterpret_cast<const unsigned char *>(ciphertext.constData()),
                static_cast<int>(ciphertext.size())) != 1) {
            return {};
        }
        totalLen += outLen;
    }
    if (EVP_DecryptFinal_ex(ctx.get(),
            reinterpret_cast<unsigned char *>(out.data()) + totalLen, &outLen) != 1) {
        return {};
    }
    totalLen += outLen;
    out.resize(totalLen);
    return out;
}

QByteArray rsaNoPaddingEncrypt(const QByteArray &plaintext, const QByteArray &publicKeyPem) {
    BioPtr bio(BIO_new_mem_buf(publicKeyPem.constData(), static_cast<int>(publicKeyPem.size())), &BIO_free);
    if (!bio) return {};
    PkeyPtr pkey(PEM_read_bio_PUBKEY(bio.get(), nullptr, nullptr, nullptr), &EVP_PKEY_free);
    if (!pkey) return {};

    const int keyBytes = EVP_PKEY_get_size(pkey.get());
    if (keyBytes <= 0 || plaintext.size() > keyBytes) return {};

    QByteArray padded(keyBytes, '\0');
    padded.replace(keyBytes - plaintext.size(), plaintext.size(), plaintext);

    PkeyCtxPtr ctx(EVP_PKEY_CTX_new(pkey.get(), nullptr), &EVP_PKEY_CTX_free);
    if (!ctx || EVP_PKEY_encrypt_init(ctx.get()) != 1
        || EVP_PKEY_CTX_set_rsa_padding(ctx.get(), RSA_NO_PADDING) != 1) {
        return {};
    }
    size_t outLen = 0;
    if (EVP_PKEY_encrypt(ctx.get(), nullptr, &outLen,
            reinterpret_cast<const unsigned char *>(padded.constData()),
            static_cast<size_t>(padded.size())) != 1) {
        return {};
    }
    QByteArray out(static_cast<qsizetype>(outLen), '\0');
    if (EVP_PKEY_encrypt(ctx.get(),
            reinterpret_cast<unsigned char *>(out.data()), &outLen,
            reinterpret_cast<const unsigned char *>(padded.constData()),
            static_cast<size_t>(padded.size())) != 1) {
        return {};
    }
    out.resize(static_cast<qsizetype>(outLen));
    return out.toHex();
}

QByteArray gunzip(const QByteArray &compressed, bool *ok) {
    if (ok) *ok = false;
    if (compressed.isEmpty()) return {};

    z_stream zs{};
    zs.next_in = reinterpret_cast<Bytef *>(const_cast<char *>(compressed.constData()));
    zs.avail_in = static_cast<uInt>(compressed.size());
    if (inflateInit2(&zs, 16 + MAX_WBITS) != Z_OK) return {};

    QByteArray output;
    char chunk[16384];
    int ret = Z_OK;
    do {
        zs.next_out = reinterpret_cast<Bytef *>(chunk);
        zs.avail_out = sizeof(chunk);
        ret = inflate(&zs, 0);
        if (ret != Z_OK && ret != Z_STREAM_END) {
            inflateEnd(&zs);
            return {};
        }
        const qsizetype produced = static_cast<qsizetype>(sizeof(chunk) - zs.avail_out);
        if (output.size() + produced > kMaxGunzipBytes) {
            inflateEnd(&zs);
            return {};
        }
        output.append(chunk, produced);
    } while (ret != Z_STREAM_END);

    inflateEnd(&zs);
    if (ok) *ok = true;
    return output;
}

WeapiPayload weapiEncrypt(const QByteArray &jsonPayload, const QByteArray &fixedSecretKey) {
    WeapiPayload out;
    const QByteArray secretKey = fixedSecretKey.isEmpty() ? randomBase62(16) : fixedSecretKey;
    if (secretKey.size() != 16) return out;

    const QByteArray iv(kIv, 16);
    const QByteArray first = aesEncrypt(jsonPayload, AesMode::Cbc128, QByteArray(kPresetKey, 16), iv).toBase64();
    if (first.isEmpty()) return out;
    const QByteArray second = aesEncrypt(first, AesMode::Cbc128, secretKey, iv).toBase64();
    if (second.isEmpty()) return out;

    QByteArray reversed = secretKey;
    std::reverse(reversed.begin(), reversed.end());
    const QByteArray encKey = rsaNoPaddingEncrypt(reversed, QByteArray(kPublicKeyPem));
    if (encKey.isEmpty()) return out;

    out.params = second;
    out.encSecKey = encKey;
    out.ok = true;
    return out;
}

EapiPayload eapiEncrypt(const QString &uri, const QByteArray &jsonPayload) {
    EapiPayload out;
    const QByteArray uriBytes = uri.toUtf8();
    const QByteArray message = "nobody" + uriBytes + "use" + jsonPayload + "md5forencrypt";
    const QByteArray digest = QCryptographicHash::hash(message, QCryptographicHash::Md5).toHex();
    const QByteArray packed = uriBytes + "-36cd479b6b5-" + jsonPayload + "-36cd479b6b5-" + digest;
    const QByteArray encrypted = aesEncrypt(packed, AesMode::Ecb128, QByteArray(kEapiKey, 16));
    if (encrypted.isEmpty()) return out;
    out.params = encrypted.toHex().toUpper();
    out.ok = true;
    return out;
}

QJsonObject eapiDecryptResponse(const QByteArray &encryptedBytes, bool gzipped, bool *ok) {
    if (ok) *ok = false;
    QByteArray plain = aesDecrypt(encryptedBytes, AesMode::Ecb128, QByteArray(kEapiKey, 16));
    if (plain.isEmpty()) return {};
    if (gzipped) {
        bool gunzipOk = false;
        plain = gunzip(plain, &gunzipOk);
        if (!gunzipOk) return {};
    }
    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(plain, &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) return {};
    if (ok) *ok = true;
    return doc.object();
}

QByteArray xeapiSign(const QString &timestamp, const QString &nonce) {
    const QByteArray msg = (timestamp + nonce).toUtf8();
    return QMessageAuthenticationCode::hash(msg, QByteArray(kXeapiSignKey), QCryptographicHash::Sha256).toBase64();
}

XeapiPublicKey xeapiDecryptPublicKey(const QString &encryptedBase64, bool *ok) {
    if (ok) *ok = false;
    XeapiPublicKey key;
    const QByteArray cipher = QByteArray::fromBase64(encryptedBase64.toLatin1());
    const QByteArray plain = aesDecrypt(cipher, AesMode::Ecb256, xeapiStaticKey());
    if (plain.isEmpty()) return key;
    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(plain, &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) return key;
    const QJsonObject obj = doc.object();
    const QJsonValue verVal = obj.value(QStringLiteral("version"));
    key.version = verVal.isDouble() ? QString::number(verVal.toInteger()) : verVal.toString();
    key.publicKey = obj.value(QStringLiteral("publicKey")).toString();
    const QJsonValue skVal = obj.value(QStringLiteral("sk"));
    key.sk = skVal.isDouble() ? QString::number(skVal.toInteger()) : skVal.toString();
    if (ok) *ok = key.valid();
    return key;
}

QByteArray buildXeapiPlaintext(const QString &uri, const QList<QPair<QString, QString>> &formData,
                               const XeapiOptions &options) {
    // Preserve JS JSON.stringify insertion order for deterministic golden-vector equality.
    const QString contentType = options.contentType.isEmpty()
        ? QStringLiteral("application/x-www-form-urlencoded;charset=utf-8") : options.contentType;
    const QString mediaType = contentType.section(';', 0, 0).toLower();
    const QString method = options.method.isEmpty()
        ? QStringLiteral("POST") : options.method.toUpper();

    const QUrl parsed = QUrl(QStringLiteral("https://interface.music.163.com")).resolved(QUrl(uri));
    const QString initialQuery = parsed.query(QUrl::FullyEncoded);
    QString queryString = initialQuery;
    const bool hadQuery = !initialQuery.isEmpty();

    QList<QPair<QString, QString>> filtered;
    filtered.reserve(formData.size());
    for (const auto &pair : formData) {
        if (pair.first == QLatin1String("e_r")) continue;
        filtered.append(pair);
    }
    const QByteArray body = formUrlEncode(filtered);
    queryString = queryString.isEmpty()
        ? QStringLiteral("e_r=true")
        : queryString + QStringLiteral("&e_r=true");

    QList<QPair<QString, QByteArray>> jsonFields;
    if (mediaType != QLatin1String("application/x-www-form-urlencoded"))
        jsonFields.append({QStringLiteral("contentType"), jsonStringLiteral(contentType)});
    if (method != QLatin1String("POST"))
        jsonFields.append({QStringLiteral("method"), jsonStringLiteral(method)});
    if (hadQuery)
        jsonFields.append({QStringLiteral("queryString"), jsonStringLiteral(queryString)});
    if (!body.isEmpty()) {
        if (mediaType == QLatin1String("application/x-www-form-urlencoded"))
            jsonFields.append({QStringLiteral("content"), jsonStringLiteral(QString::fromLatin1(body))});
        else
            jsonFields.append({QStringLiteral("body"), jsonStringLiteral(QString::fromLatin1(body.toBase64()))});
    }
    if (!hadQuery)
        jsonFields.append({QStringLiteral("queryString"), jsonStringLiteral(queryString)});

    QByteArray out = "{";
    for (qsizetype i = 0; i < jsonFields.size(); ++i) {
        if (i > 0) out.append(',');
        out.append(jsonStringLiteral(jsonFields[i].first));
        out.append(':');
        out.append(jsonFields[i].second);
    }
    out.append('}');
    return out;
}

XeapiPayload xeapiEncrypt(const QString &uri, const QList<QPair<QString, QString>> &formData,
                          const XeapiOptions &options, const XeapiTestOverrides *overrides) {
    XeapiPayload out;
    if (!options.publicKeyState.valid()) return out;

    const QByteArray staticKey = xeapiStaticKey();
    const bool hasSession = !options.sessionKey.isEmpty();
    const QByteArray dynamicKey = hasSession
        ? options.sessionKey
        : ((overrides && overrides->dynamicKey.size() == 16) ? overrides->dynamicKey : randomBytes(16));
    if (dynamicKey.size() != 16 && dynamicKey.size() != 24 && dynamicKey.size() != 32) return out;
    const AesMode dynamicMode = dynamicKey.size() == 32
        ? AesMode::Ecb256
        : (dynamicKey.size() == 24 ? AesMode::Ecb192 : AesMode::Ecb128);

    const QByteArray plaintext = buildXeapiPlaintext(uri, formData, options);
    const QByteArray inner = aesEncrypt(plaintext, AesMode::Ecb256, staticKey);
    if (inner.isEmpty()) return out;

    const QByteArray midRand = (overrides && overrides->midRandom.size() == 16)
        ? overrides->midRandom : randomBytes(16);
    const QByteArray transformed = midTransform(inner, midRand);
    const QByteArray cRaw = aesEncrypt(transformed, dynamicMode, dynamicKey);
    if (cRaw.isEmpty()) return out;

    const QByteArray sRaw = encryptXeapiS(dynamicKey, options.publicKeyState,
        options.os.isEmpty() ? QStringLiteral("android") : options.os, overrides);
    if (sRaw.isEmpty()) return out;

    const QByteArray rPlain = (options.publicKeyState.version + QLatin1Char('|')
        + (hasSession ? options.sessionId : QString{})).toUtf8();
    const QByteArray rRaw = aesEncrypt(rPlain, AesMode::Ecb256, staticKey);
    if (rRaw.isEmpty()) return out;

    out.c = cRaw.toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals);
    out.s = sRaw.toBase64();
    out.r = rRaw.toBase64();
    out.ok = true;
    return out;
}

QJsonObject xeapiDecryptResponse(const QByteArray &encryptedBytes, bool *ok) {
    if (ok) *ok = false;
    QByteArray plain = aesDecrypt(encryptedBytes, AesMode::Ecb128, QByteArray(kEapiKey, 16));
    if (plain.isEmpty()) return {};
    if (plain.size() >= 2 && static_cast<unsigned char>(plain[0]) == 0x1f
        && static_cast<unsigned char>(plain[1]) == 0x8b) {
        bool gunzipOk = false;
        plain = gunzip(plain, &gunzipOk);
        if (!gunzipOk) return {};
    }
    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(plain, &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) return {};
    if (ok) *ok = true;
    return doc.object();
}

} // namespace MusicProviders::Netease
