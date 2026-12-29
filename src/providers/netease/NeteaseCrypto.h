#pragma once

#include <QByteArray>
#include <QJsonObject>
#include <QList>
#include <QMap>
#include <QPair>
#include <QString>

namespace MusicProviders::Netease {

enum class AesMode {
    Cbc128,
    Ecb128,
    Ecb192,
    Ecb256,
};

struct WeapiPayload {
    QByteArray params;     // base64
    QByteArray encSecKey;  // lowercase hex
    bool ok = false;
};

struct EapiPayload {
    QByteArray params;     // uppercase hex
    bool ok = false;
};

struct XeapiPublicKey {
    QString version;
    QString publicKey; // base64 raw 32-byte X25519 public key
    QString sk;
    bool valid() const { return !publicKey.isEmpty() && !sk.isEmpty(); }
};

struct XeapiOptions {
    XeapiPublicKey publicKeyState;
    QString sessionId;
    QByteArray sessionKey; // raw bytes (usually 16 ASCII/utf8 bytes if set)
    QString os = QStringLiteral("android");
    QString method = QStringLiteral("POST");
    QString contentType = QStringLiteral("application/x-www-form-urlencoded;charset=utf-8");
};

// Optional deterministic overrides used solely by unit tests to compare against golden vectors.
struct XeapiTestOverrides {
    QByteArray dynamicKey;        // 16 bytes
    QByteArray midRandom;         // 16 bytes
    QByteArray ephemeralPrivKey;  // 32 bytes raw X25519 private key
    QByteArray gcmIv;             // 12 bytes
};

struct XeapiPayload {
    QByteArray c; // base64url without padding
    QByteArray s; // base64
    QByteArray r; // base64
    bool ok = false;
};

QByteArray randomBytes(int length);
QByteArray randomBase62(int length);
QByteArray formUrlEncode(const QList<QPair<QString, QString>> &pairs);
QMap<QString, QString> parseCookies(const QString &cookieHeader);
QString formatCookies(const QMap<QString, QString> &cookies);

QByteArray aesEncrypt(const QByteArray &plaintext, AesMode mode, const QByteArray &key, const QByteArray &iv = {});
QByteArray aesDecrypt(const QByteArray &ciphertext, AesMode mode, const QByteArray &key, const QByteArray &iv = {});
QByteArray rsaNoPaddingEncrypt(const QByteArray &plaintext, const QByteArray &publicKeyPem);
QByteArray gunzip(const QByteArray &compressed, bool *ok = nullptr);

WeapiPayload weapiEncrypt(const QByteArray &jsonPayload, const QByteArray &fixedSecretKey = {});
EapiPayload eapiEncrypt(const QString &uri, const QByteArray &jsonPayload);
QJsonObject eapiDecryptResponse(const QByteArray &encryptedBytes, bool gzipped = false, bool *ok = nullptr);

QByteArray xeapiSign(const QString &timestamp, const QString &nonce);
XeapiPublicKey xeapiDecryptPublicKey(const QString &encryptedBase64, bool *ok = nullptr);
QByteArray buildXeapiPlaintext(const QString &uri, const QList<QPair<QString, QString>> &formData, const XeapiOptions &options);
XeapiPayload xeapiEncrypt(const QString &uri, const QList<QPair<QString, QString>> &formData,
                          const XeapiOptions &options, const XeapiTestOverrides *overrides = nullptr);
QJsonObject xeapiDecryptResponse(const QByteArray &encryptedBytes, bool *ok = nullptr);

// Exposed constants for tests and NeteaseClient.
const char *weapiIv();
const char *weapiPresetKey();
const char *eapiKey();
const char *weapiPublicKeyPem();
QByteArray xeapiStaticKey();

} // namespace MusicProviders::Netease
