# App Store Connect metadata: HoldWindow

Bundle ID `com.tzutalin.HoldWindow` · SKU `holdwindow-mac` · Primary category Productivity, secondary Utilities · Price Free · Age rating 4+
Copyright: `2026 TzuTa Lin`
Support URL: https://tzutalin.github.io/MacHoldWindow/support.html
Marketing URL: https://tzutalin.github.io/MacHoldWindow/
Privacy Policy URL: https://tzutalin.github.io/MacHoldWindow/privacy.html
App Privacy: **Data Not Collected**
Availability: all countries except China mainland (drop it if its filing requirements block submission; see RELEASE_SOP.md)

Limits: Name ≤ 30 · Subtitle ≤ 30 · Keywords ≤ 100 bytes, comma-separated, no spaces after commas, and no words already in the name or subtitle · Promotional text ≤ 170.

## Per-locale text

Every App Store locale (50: en-US primary plus 49 others) has its name, subtitle, keywords, promotional text and description in `packaging/app-store/locales/<asc-locale>.json`. Those files are the source of truth. `scripts/check-store-locales.py` (or `make strings`) checks the limits above. App Store Connect uses region codes for some files: `bn` → `bn-BD`, `gu`/`kn`/`ml`/`mr`/`or`/`pa`/`ta`/`te` → `-IN`, `ur` → `ur-PK`, `sl` → `sl-SI`.

The app UI is translated into the same languages in `Resources/<lang>.lproj/Localizable.strings` (en is the source; en-AU/en-CA/en-GB fall back to en). `scripts/check-strings.py` checks that every language has every key, with matching format specifiers.

## Screenshots

Mac screenshots must be 16:10, one of 1280×800, 1440×900, 2560×1600 or 2880×1800. The set is generated from `docs/release-evidence/screenshots/` into `packaging/app-store/screenshots/` (see RELEASE_SOP.md).
