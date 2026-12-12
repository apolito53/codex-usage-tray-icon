# Durable project notes

- The Play edition uses `com.apolito.allowancemeter` and an independent upload
  key. It installs beside the private sideload and requires its own sign-in.
  The [store handoff](android/play/README.md) and [signing instructions](android/README.md#google-play-build)
  are canonical; keep signing material and submission contact details out of Git.
- The standalone sideload uses `com.apolito.codexusage.meter`. An existing
  0.2.0 session can be updated under `com.apolito.codexusage.preview` using
  `-PupdatePreviewPackage=true` and its original signing key. Keep the
  signing key local. Its native account library uses Codex’s managed device authorization
  and passive allowance client. Android’s HTTPS transport sends the account
  requests, and permanent credentials use Android Keystore
  encryption. See [Android setup](android/README.md) for the build inputs.

- Windows uses .NET Framework and its C# compiler; reflection tests loading
  System.Web.Extensions need Windows PowerShell 5.1, not PowerShell 7.
- Purchased credits are `credits` on the selected rate-limit bucket, with
  `balance: string | null`, `unlimited: boolean`, and `hasCredits: boolean`.
  Verified against the installed CLI's generated protocol on 2026-10-17.
  `hasCredits` alone does not establish a numeric balance. Keep decimal strings
  without floating-point conversion; do not infer dollars or free resets.
- Free reset credits are a separate top-level `rateLimitResetCredits` summary.
- Successful missing credit data clears a prior balance to unavailable. Failed
  requests retain the last complete snapshot with offline/stale indicators.
- Keep the [Windows launcher](README.md#diagnostics) independent of the
  terminal job. Check actual writes for MSIX redirection and verify the tray
  before changing desktop startup. A correct Run value can still point at
  a build blocked by Windows Code Integrity.
