---
title: Bundle Certum Trusted Root CA for Karlsruhe Canteen on Older Android Devices
date: 2026-12-12
category: integration-issues
tags: [canteen, tls, certificates, android, sw-ka]
---

# Bundle Certum Trusted Root CA for Karlsruhe Canteen on Older Android Devices

## Problem
- `www.sw-ka.de` renewed its TLS certificate (Dec 2026) under `Certum DV TLS G2 R39 CA` → `Certum Trusted Root CA` (`O=Asseco Data Systems S.A.`, SHA-256 `FE:76:96:57:38:55:77:3E:37:A9:5E:7A:D4:D9:CC:96:C3:01:57:C1:5D:31:76:5B:A9:B1:57:04:E1:AE:78:FD`).
- Older Android/HarmonyOS devices without Conscrypt APEX updates (e.g., Huawei MatePad MRDI-W09 on Android 12 with 2021-10-05 system CA store) lack `Certum Trusted Root CA` in `/system/etc/security/cacerts/`.
- `CanteenScraper` failed with `HandshakeException: CERTIFICATE_VERIFY_FAILED: self signed certificate in certificate chain` (swallowed by `http_client_helper` into `CanteenRequestFailed`), preventing Karlsruhe canteen menus from loading.

## Solution
- Added `Certum Trusted Root CA` alongside `HARICA TLS RSA Root CA 2021` in `RaplaHttpOverrides` (`lib/common/util/rapla_tls_override.dart`), loading each bundled root independently into `SecurityContext`.
- Verified live on the Huawei MatePad MRDI-W09: raw `HttpClient` failed with `HandshakeException`, while `RaplaHttpOverrides` + `CanteenScraper` loaded 5 days / 28 meals cleanly.
