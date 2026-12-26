# Google Play release checklist

## Information supplied by the repository

- Package configuration is protected by `KHARCHA_APPLICATION_ID`
- Release signing is fail-closed
- Target SDK is defined by the Flutter/Android toolchain
- Notification, location, foreground-service, and network declarations exist
- In-app account deletion exists
- Prominent in-app background location disclosure runs before `ACCESS_BACKGROUND_LOCATION` (`docs/background-location-review.md`)
- In-app Privacy Policy links exist on Login and Profile, driven by `PRIVACY_POLICY_URL` (no placeholder fallback)
- Public deletion and draft privacy pages are prepared under the API service

## Operator information still required

- Legal operator name
- Privacy-policy operator email and mailing address
- Effective dates
- Public privacy-policy URL
- Public terms URL if used
- App support email and support URL
- Data-retention period and data-deletion deadline
- Data Safety answers
- Content rating answers
- Target audience answers
- Store title and descriptions
- Screenshot set
- 1024x1024 store icon
- 1024x500 feature graphic
- Background-location approval justification
- App reviewer account and credentials
- A public account-deletion URL

Do not submit without replacing every `[OPERATOR ...]` draft placeholder.
