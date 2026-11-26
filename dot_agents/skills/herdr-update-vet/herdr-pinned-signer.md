# Herdr pinned signer

Read by the `herdr-update-vet` skill (Step 3, Authenticode). Agents must never edit this file. Only the user changes it, after approving a first sighting.

Why subject and issuer, not thumbprint: Herdr signs with Azure Artifact Signing, which issues certificates valid for about 3 days. Every release has a new certificate, so a thumbprint pin would fail every time.

## Pin

Status: NOT YET APPROVED. The first sighting below is a candidate only. Until the user fills in "Approved", an agent reports the signer as "first time seen" and does not treat it as a pass.

- Subject: `CN=herdr, O=herdr, L=Wilmington, S=Delaware, C=US`
- Issuer starts with: `CN=Microsoft ID Verified CS AOC CA` (the trailing number rotates)
- Signature status: `Valid`, with a Microsoft timestamp countersignature

## Approved

- Approved by: (user)
- Approved on: (date)
- Against version: (app version)

## First sighting (candidate, informational only)

- App 0.1.18, seen 2026-11-26
- Thumbprint `F3711BD0D3699140773DC259C35E449E0DF041E9` (not matched on, kept for the record)
- Certificate valid 2026-11-22 to 2026-11-25, timestamp countersigned by Microsoft Public RSA Time Stamping Authority

## Change log

Add a line each time the pin changes, with the date and the reason.
