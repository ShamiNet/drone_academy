# Academy release workflow

Follow `.cursor/rules/academy-releases.mdc` for every production release after development.
Use `scripts/Publish-Academy.ps1`: it increments the version, publishes and verifies the downloadable APK, then enforces the new minimum supported version. Do not publish unversioned production builds or raise the minimum version before the public APK is verified.
Preserve the owner's authority and all data and access of the other application sharing this Firebase project.
