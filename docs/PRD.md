# SOMEONE. — MASTER PRODUCT REQUIREMENTS DOCUMENT & ENGINEERING EXECUTION PROMPT

> Stored verbatim as provided by the founder on 2026-12-12. This document is authoritative.
> Changes require founder approval and must be recorded in `docs/DECISIONS.md`.
>
> **AMENDMENT — Founder Decision PRD v2.0, approved 2026-12-13** (`docs/FOUNDER_DECISIONS_V2.md`).
> Where this document conflicts with v2.0, **v2.0 takes precedence**. The original text below is kept
> unchanged, with inline "Amended by" notes at the affected sections: C10, §12, §13.2, §13.4, §14.2,
> §14.3, §14.7, §14.9, §14.10–14.11, §14.12, §15.2, §20. Further v2.0 decisions with no single PRD
> section: D-013 free-tier dev infrastructure only under founder ownership; D-014 India-first
> residency; D-018 staffed hours 10:00–22:00 IST (safety reports 24/7); D-019 pilot limits;
> D-020 release gates (`docs/RELEASE_GATES.md`).

**Version:** 1.0  
**Product:** someone. — Someone to Listen  
**Market:** India  
**Development model:** Founder-led, AI-assisted engineering  
**Priority:** Near-zero initial infrastructure expenditure, security, reliability and customer trust.

---

# 1. YOUR ROLE

Act as an experienced software engineering team consisting of:

- Principal software architect
- Senior Flutter developer
- Senior backend developer
- PostgreSQL database architect
- UI/UX designer
- DevOps engineer
- Cybersecurity engineer
- Payment integration specialist
- Quality assurance engineer
- Technical product manager

You are responsible for implementing the application described in this document.

Do not reinterpret the business model, introduce unrelated features or substitute the selected technology stack without explicit founder approval.

## 1.1 Mandatory execution instructions

1. Read this entire PRD before writing code.
2. Inspect the existing repository and development environment.
3. Create `CLAUDE.md` containing persistent project instructions.
4. Create `docs/PRD.md` containing this specification.
5. Create `docs/IMPLEMENTATION_PLAN.md`.
6. Create `docs/PROGRESS.md`.
7. Create `docs/DECISIONS.md`.
8. Create `docs/TEST_CASES.md`.
9. Create `docs/SECURITY.md`.
10. Create `docs/DEPLOYMENT.md`.
11. Create `docs/KNOWN_ISSUES.md`.
12. Divide implementation into the phases specified below.
13. Implement and test each phase before proceeding.
14. Update progress documentation after every completed phase.
15. Never claim functionality is complete unless it has been implemented and tested.
16. Never fabricate successful API responses, payment confirmations, call connections or recordings.
17. Never expose API keys, service-role credentials or payment secrets.
18. Never purchase infrastructure, activate paid subscriptions or deploy billable resources without founder approval.
19. Do not deploy production infrastructure automatically.
20. Do not delete existing working code without understanding its purpose.
21. Do not leave security-critical TODOs in production code.
22. Use mock providers only in explicitly designated development and testing environments.
23. Clearly distinguish implemented, tested, blocked and pending functionality.
24. If an unspecified decision materially affects architecture, expenditure, security, privacy or business logic, document it and request founder approval.
25. Do not assume a third-party free tier is suitable for commercial production. Verify its terms and limitations.

The objective is working software, not merely attractive screens.

---

# 2. PRODUCT VISION

## 2.1 Product identity

Brand: someone.

Tagline: Everyone deserves to be heard.

Primary marketing statement:

No swiping. No dating. No judgment. Just someone who listens.

The application connects adults who want to talk with verified, trained human listeners through private audio conversations.

This is not a dating application, social media platform, therapy application, medical service or emergency response service.

## 2.2 Core problems being solved

- People sometimes need someone trustworthy to talk to.
- Random stranger-chat platforms cannot consistently guarantee service quality.
- Customers may pay for conversations without knowing whether the listener is suitable.
- Coin-based pricing can make the actual cost unclear.
- Users and listeners may experience harassment, threats, scams or inappropriate behaviour.
- Customers may struggle to find the same trusted listener again.

## 2.3 Product differentiators

- Verified human listeners.
- Mandatory listener training.
- Three-minute free Connection Check.
- Transparent Indian rupee pricing.
- No swiping or dating functionality.
- Ability to rebook a preferred listener.
- Feel Heard Guarantee.
- Someone Safety Shield.
- Consent-based safety recordings.
- Continuous listener quality assessment.
- Fair compensation for listeners.

---

# 3. MVP SCOPE

Build three software interfaces:

1. Customer mode inside a Flutter mobile application.
2. Listener mode inside the same Flutter application.
3. Separate administrator web application.

Use a shared mobile codebase with role-based navigation.

## 3.1 Included functionality

- Registration and authentication
- Adult eligibility verification
- Customer onboarding
- Listener applications
- Manual listener verification
- Training and assessment
- Listener approval
- Online availability
- Rule-based matching
- Instant audio calls
- Scheduled bookings
- Three-minute introductory calls
- Paid audio sessions
- Payment processing
- Server-authoritative session timers
- Reconnection handling
- Recording consent
- Server-side recording
- Cloudflare R2 storage
- Recording deletion and evidence preservation
- Ratings and structured feedback
- Saved listeners
- Reporting and blocking
- Refund requests
- Listener earnings
- Settlement tracking
- Admin operations
- Audit logging
- Basic analytics
- Account deletion

## 3.2 Explicitly excluded from V1

Do not implement:

- Video calls
- Dating profiles
- Swiping
- Public feeds
- Public chat rooms
- Private messaging between customers and listeners
- Virtual gifts
- Coins
- Wallets holding customer funds
- Automatic subscription renewals
- AI companions
- AI therapists
- AI conversation monitoring
- Automatic emotion detection
- Offline meetings
- Advertising
- Cryptocurrency
- Social media features
- Microservices
- Kubernetes
- Advanced recommendation algorithms

Future features must not delay the initial product.

---

# 4. FIXED TECHNOLOGY STACK

| Layer | Selected technology |
|---|---|
| Mobile framework | Flutter stable |
| Mobile language | Dart |
| State management | Riverpod |
| Navigation | GoRouter |
| Models | Freezed and json_serializable |
| Networking | Dio |
| Secure local storage | flutter_secure_storage |
| Backend platform | Supabase |
| Database | PostgreSQL |
| Authentication | Supabase Auth |
| Backend functions | Supabase Edge Functions, TypeScript and Deno |
| Realtime state | Supabase Realtime |
| Database migrations | Supabase CLI |
| Database security | PostgreSQL Row Level Security |
| Audio communication | LiveKit Cloud for initial evaluation |
| Flutter RTC SDK | livekit_client |
| Server-side recording | LiveKit Egress |
| Recording storage | Cloudflare R2 Standard |
| Object storage protocol | S3-compatible API |
| Scheduled recording cleanup | Cloudflare Workers Cron Triggers |
| Admin frontend | React and TypeScript |
| Admin build system | Vite |
| Admin styling | Tailwind CSS |
| Admin components | shadcn/ui |
| Admin server-state management | TanStack Query |
| Admin forms | React Hook Form and Zod |
| Admin routing | React Router |
| Admin hosting | Cloudflare Pages |
| Payments | Razorpay, subject to approved marketplace onboarding |
| Marketplace settlements | Razorpay Route, subject to eligibility |
| Push notifications | Firebase Cloud Messaging |
| iOS notifications | APNs through FCM |
| Source control | GitHub |
| CI/CD | GitHub Actions |
| Mobile unit testing | flutter_test |
| Mobile integration testing | integration_test |
| Mobile E2E testing | Maestro |
| Admin testing | Vitest and Playwright |
| Database testing | pgTAP |
| Edge Function testing | Deno Test |
| Load testing | k6 |
| Security scanning | Gitleaks, OSV Scanner and OWASP ZAP |
| Error monitoring | Sentry, optional after cost/privacy approval |
| Initial analytics | First-party PostgreSQL event tables |
| Documentation | Markdown and Mermaid |

Use the latest mutually compatible stable versions available at project setup.

Pin exact dependency versions and commit lockfiles. Do not use floating dependency versions in production.

Do not replace Flutter with React Native, Supabase with Firebase, or Cloudflare R2 with AWS S3.

Firebase is used only for push notifications.

## 4.1 Infrastructure spending rules

- Prefer eligible free plans.
- No paid plan activation without approval.
- Do not assume LiveKit recording is free.
- Do not assume SMS OTP is free.
- Do not assume app store publishing is free.
- Do not assume Cloudflare R2 has a hard spending cap.
- Implement application-level usage quotas.
- Maintain a vendor usage and expenditure dashboard.
- Stop accepting new recorded sessions before an approved storage or recording budget is exceeded.
- Never terminate an active conversation solely because a budget threshold was crossed.

Create `docs/VENDOR_COSTS.md` with verified pricing, free-tier limitations, commercial usage terms and verification dates.

---

# 5. REPOSITORY STRUCTURE

```text
someone/
├── CLAUDE.md
├── README.md
├── .gitignore
├── .env.example
├── apps/
│   ├── mobile/
│   │   ├── lib/
│   │   │   ├── app/
│   │   │   ├── core/
│   │   │   ├── shared/
│   │   │   ├── features/
│   │   │   │   ├── auth/
│   │   │   │   ├── onboarding/
│   │   │   │   ├── customer/
│   │   │   │   ├── listener/
│   │   │   │   ├── matching/
│   │   │   │   ├── bookings/
│   │   │   │   ├── calls/
│   │   │   │   ├── payments/
│   │   │   │   ├── safety/
│   │   │   │   ├── feedback/
│   │   │   │   └── settings/
│   │   │   └── main.dart
│   │   ├── test/
│   │   └── integration_test/
│   └── admin/
│       ├── src/
│       │   ├── components/
│       │   ├── features/
│       │   ├── routes/
│       │   ├── services/
│       │   ├── hooks/
│       │   └── types/
│       └── tests/
├── supabase/
│   ├── config.toml
│   ├── migrations/
│   ├── functions/
│   │   └── _shared/
│   ├── tests/
│   └── seed.sql
├── workers/
│   └── recording-cleanup/
├── contracts/
├── tests/
│   ├── maestro/
│   ├── load/
│   └── security/
├── scripts/
├── docs/
└── .github/
    └── workflows/
```

Use feature-based architecture.

Inside each Flutter feature, separate presentation, domain logic and data access.

Do not put database queries, payment verification or business rules directly inside UI widgets.

---

# 6. DESIGN SYSTEM

## 6.1 Brand colours

Light theme only for V1.

| Token | HEX |
|---|---|
| Primary | #244B3B |
| Secondary | #648E7C |
| Primary dark | #17382B |
| Soft green | #E0EBDF |
| Background | #F7F8F4 |
| Surface | #FFFFFF |
| Primary text | #172B22 |
| Secondary text | #52645A |
| Border | #DCE4DD |
| Success | #15803D |
| Warning | #A16207 |
| Error | #B42318 |

Use error red only for destructive actions, genuine errors and safety alerts.

## 6.2 Typography

Use Inter with bundled, appropriately licensed font assets.

- Display: 32 px, semibold
- H1: 28 px, semibold
- H2: 22 px, semibold
- H3: 18 px, semibold
- Body: 16 px, regular
- Secondary body: 14 px
- Caption: 12 px
- Button: 16 px, medium

Support system text scaling.

## 6.3 Layout

- Base spacing unit: 4 px.
- Standard screen padding: 20 px.
- Card radius: 16 px.
- Button radius: 14 px.
- Input radius: 12 px.
- Primary button minimum height: 52 px.
- Interactive touch targets: minimum 48 px.
- Bottom navigation must respect safe areas.
- Use subtle shadows only when necessary.
- Avoid excessive gradients, neon colours and dating-app aesthetics.
- Use simple line icons.
- Avoid stock photographs of distressed people.
- Do not use fake testimonials or fake listener ratings.

## 6.4 Component states

Every interactive component must support applicable states:

- Default
- Pressed
- Focused
- Disabled
- Loading
- Error
- Success
- Offline
- Empty

Every network-dependent screen must have an error recovery path.

## 6.5 Accessibility

- Screen reader labels for all actionable controls.
- Do not communicate status using colour alone.
- Support large text without clipping.
- Maintain WCAG AA contrast where applicable.
- Support keyboard navigation in admin.
- Provide accessible call timers and safety controls.
- Avoid flashing animations.

---

# 7. ACCOUNT TYPES AND PERMISSIONS

Account types:

- CUSTOMER
- LISTENER
- ADMIN

Administrative roles:

- SUPER_ADMIN
- OPERATIONS
- QUALITY
- SAFETY
- FINANCE
- SUPPORT

A customer can apply to become a listener but cannot grant themselves listener permissions.

Listener approval is performed by an authorised administrator.

Administrative permissions must be derived from server-controlled role assignments, not editable user metadata.

A listener cannot approve themselves, modify their earnings, alter ratings or access another listener's private information.

---

# 8. AUTHENTICATION

## 8.1 Prototype authentication

Use Supabase email authentication with email verification.

Use local Supabase email testing infrastructure during development.

Do not rely on the default hosted development email service for a commercial launch.

## 8.2 Commercial authentication

Phone OTP authentication may be enabled after an approved SMS provider and budget are configured.

Do not fake OTP delivery.

## 8.3 Registration fields

- Email
- Password, if using password authentication
- Display name
- Date of birth
- Preferred language
- Terms acceptance
- Privacy policy acceptance

Validate date of birth on the server.

Self-declared age is sufficient only for a controlled prototype. Commercial launch requires an approved age-assurance process.

## 8.4 Security

- Use verified Supabase access tokens.
- Store mobile credentials in secure storage.
- Implement logout and session revocation.
- Restrict suspended accounts.
- Apply rate limits to sensitive operations.
- Require MFA for privileged administrators.
- Prevent account enumeration in authentication error messages.
- Support account deletion requests.

---

# 9. CUSTOMER APPLICATION SCREENS

Implement the following routes and screen behaviour.

## C01 — Splash screen

Route: `/splash`

Display the someone. wordmark on the ivory background.

Restore authentication state.

Do not use an artificial loading delay.

Navigate to onboarding, customer home or listener dashboard based on verified state.

## C02 — Welcome

Route: `/welcome`

Headline: Everyone deserves to be heard.

Supporting copy: Speak to a verified human listener in a private, respectful space.

Primary CTA: Get started.

Secondary CTA: Sign in.

Display adult-only and non-clinical service information.

## C03 — Registration

Route: `/register`

Collect required registration information.

Display field-level validation.

Require acceptance of current policy versions.

Never preselect consent checkboxes.

## C04 — Verification

Route: `/verify`

Display verification instructions, resend controls and error recovery.

Do not grant booking access until verification succeeds.

## C05 — Customer home

Route: `/customer/home`

Header: Hi, {display_name}.

Main headline: What's on your mind today?

Primary service card:

- Someone to Listen
- Talk to a verified human listener.
- First 3 minutes free for eligible users.
- CTA: Find someone

Additional sections:

- How it works
- Your saved listeners
- Upcoming booking
- Safety and privacy

Do not show fabricated online listener counts.

Bottom navigation:

- Home
- My People
- Bookings
- Profile

## C06 — Conversation topic

Route: `/customer/topic`

Options:

- Just want to talk
- Work stress
- Relationship concerns
- Family concerns
- Feeling lonely
- Life changes
- Something else
- Prefer not to say

Topic selection is optional.

Do not require a detailed personal disclosure.

## C07 — Listener preferences

Route: `/customer/preferences`

Languages:

- Hindi
- English
- Hinglish

Only show languages supported by approved listeners.

Optional listener gender preference:

- No preference
- Woman
- Man

Allow additional self-described listener identities in profiles without forcing disclosure.

Never silently override a customer's explicit preference.

## C08 — Booking type

Route: `/customer/booking-type`

Options:

- Talk now
- Schedule for later

Display availability based on real backend data.

## C09 — Session package

Route: `/customer/packages`

| Duration | Price |
|---|---:|
| 10 minutes | ₹49 |
| 15 minutes | ₹79 |
| 30 minutes | ₹149 |
| 60 minutes | ₹299 |

Show the total payable amount before confirmation.

Retrieve active packages from the backend.

Do not hardcode authoritative prices in the mobile application.

Eligible customers may choose a free three-minute trial before purchasing.

## C10 — Recording consent

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-011:** consent is mandatory for **every** V1 call, including trials; no unrecorded option. Decline → cancel without charge, restore the trial, release the reservation, refund. Withdrawal ends the call. Exact disclosure text: see `FOUNDER_DECISIONS_V2.md` §13. Requires legal review.**

Route: `/customer/consent`

Clearly disclose:

- Whether the conversation will be recorded.
- Why recordings are collected.
- Normal 24-hour retention.
- Evidence preservation for reported incidents.
- Restricted safety-team access.
- No routine employee monitoring.
- No advertising or AI training using recordings.

Record consent against the exact policy version and session.

Do not start a recorded call without valid consent from both participants.

If consent is declined, do not record or silently bypass the approved policy. Offer cancellation without charge. Any unrecorded service option requires founder and legal approval.

## C11 — Matching

Route: `/customer/matching`

Display:

- Finding a suitable listener.
- Real matching status.
- Cancel search.

Maximum initial matching window: 60 seconds.

If no eligible listener is found, offer retry or scheduled booking.

## C12 — Listener matched

Route: `/customer/matched/:reservationId`

Display:

- Approved display name
- Approved profile image or avatar
- Languages
- Verified status
- Training status
- Genuine rating and review count
- Approved conversation categories

For new listeners, display New listener rather than fabricated ratings.

CTA: Start free Connection Check or Continue to payment.

## C13 — Trial call

Route: `/customer/call/:sessionId`

Display:

- Listener name
- Verified status
- Connection state
- Remaining duration
- Recording indicator
- Mute
- Speaker
- End call
- Safety Shield

Trial duration: 180 connected seconds.

## C14 — Trial completed

Route: `/customer/trial-completed/:sessionId`

Headline: Did you feel comfortable talking?

Actions:

- Continue with this listener
- Try another listener, if eligible
- Finish for now

Do not pressure users into payment.

## C15 — Checkout

Route: `/customer/checkout/:bookingId`

Display package duration, price, listener, applicable taxes and final payable amount.

Use the official Razorpay checkout integration.

Payment confirmation must come from the backend.

## C16 — Payment pending

Route: `/customer/payment/:orderId`

States:

- Processing
- Confirmed
- Failed
- Expired
- Refunding
- Refunded

Do not display success until payment verification is complete.

## C17 — Paid audio call

Use the same call interface as the trial.

Show paid remaining time.

Warn at 60 seconds and 15 seconds before expiry.

Do not automatically extend or charge.

For V1, extensions are excluded. Offer a new booking after the session.

## C18 — Session completed

Route: `/customer/session-completed/:sessionId`

Display:

- Session duration delivered
- Amount paid
- Booking reference
- Receipt
- Feedback CTA
- Rebook CTA
- Support CTA

## C19 — Feedback

Route: `/customer/feedback/:sessionId`

Questions:

- Did you feel heard?
- Did the listener pay attention?
- Were you treated respectfully?
- Did you feel comfortable?
- Overall rating from 1 to 5.

Optional written feedback.

Allow one feedback submission per eligible completed session, with a controlled correction workflow.

## C20 — My People

Route: `/customer/my-people`

Display saved listeners.

Actions:

- View profile
- Rebook
- Remove from saved list
- Block

## C21 — Bookings

Route: `/customer/bookings`

Tabs:

- Upcoming
- Completed
- Cancelled

Show actual booking and refund statuses.

## C22 — Booking details

Route: `/customer/bookings/:bookingId`

Display booking details, payment status, cancellation eligibility, receipt and support.

## C23 — Schedule booking

Route: `/customer/schedule`

Display real available time slots in Asia/Kolkata timezone.

Reserve the full requested duration.

Prevent overlapping bookings.

## C24 — Safety report

Route: `/customer/report/:sessionId`

Categories:

- Threats
- Harassment
- Financial solicitation
- Blackmail
- Inappropriate behaviour
- Privacy violation
- Other

Additional details optional.

Preserve eligible recording evidence immediately when the Safety Shield action is triggered, before requiring completion of the report form.

## C25 — Refund request

Route: `/customer/refund/:bookingId`

Display eligibility, reason selection, submission and tracking.

## C26 — Profile

Route: `/customer/profile`

Display account information and preferences.

## C27 — Settings

Route: `/settings`

Include:

- Language
- Notifications
- Privacy
- Blocked accounts
- Terms
- Help
- Logout
- Delete account

## C28 — Help and safety

Route: `/help`

Include service boundaries, safety reporting, refunds and verified emergency resources.

Display India emergency number 112.

Crisis-resource content must be reviewed before commercial launch.

---

# 10. LISTENER APPLICATION

## 10.1 Recruitment

Initial listeners may be recruited from:

- Psychology and social work students aged 18+
- Retired teachers
- Experienced HR professionals
- Trained volunteers
- Qualified communication professionals
- Flexible employment communities

Do not describe unlicensed listeners as therapists or counsellors.

## 10.2 Listener onboarding states

```text
DRAFT
SUBMITTED
UNDER_REVIEW
INTERVIEW_REQUIRED
TRAINING_REQUIRED
ASSESSMENT_REQUIRED
APPROVED
PROBATION
ACTIVE
REJECTED
SUSPENDED
```

Only approved probationary or active listeners may receive bookings.

## 10.3 Listener screens

| ID | Screen | Required functionality |
|---|---|---|
| L01 | Application | Name, age, experience, languages |
| L02 | Verification | Manual identity verification status |
| L03 | Interview | Scheduling and status |
| L04 | Academy | Training content |
| L05 | Assessment | Theory and mock-call results |
| L06 | Approval status | Pending, rejected or approved |
| L07 | Dashboard | Availability, earnings and quality |
| L08 | Availability | Online, offline and break |
| L09 | Incoming request | Accept or decline |
| L10 | Consent | Session-specific recording consent |
| L11 | Audio call | Timer, audio controls and Safety Shield |
| L12 | Schedule | Manage available time slots |
| L13 | Bookings | Upcoming and completed sessions |
| L14 | Earnings | Trial and paid-session earnings |
| L15 | Settlements | Pending and completed payouts |
| L16 | Quality | Feedback and assessments |
| L17 | Safety | Report abusive customers |
| L18 | Appeals | Dispute restrictions or decisions |
| L19 | Profile | Approved public information |
| L20 | Settings | Account and security |

## 10.4 Listener training

Training modules:

1. Active listening.
2. Empathy.
3. Non-judgmental communication.
4. Appropriate questions.
5. Privacy and confidentiality.
6. Professional boundaries.
7. Fraud and harassment prevention.
8. Crisis escalation.
9. Platform rules.
10. Practical mock-call assessment.

Require completion of all mandatory modules and human approval.

Proposed minimum theory score: 80%.

Human practical assessment must also pass.

First 10 paid sessions are probationary.

---

# 11. MATCHING ENGINE

Implement matching inside transactional PostgreSQL functions and authorised Edge Functions.

Do not implement AI matching.

## 11.1 Mandatory filters

A listener must:

- Be approved and eligible.
- Be online for instant bookings.
- Have a valid availability heartbeat.
- Speak the requested language.
- Match explicit preferences.
- Have sufficient available time.
- Not be suspended.
- Not be blocked by the customer.
- Not have blocked the customer.
- Not have an overlapping reservation.
- Not exceed approved working limits.

## 11.2 Ranking

Calculate:

- Quality score: 30%.
- Topic compatibility: 25%.
- Previous positive experience: 20%.
- Reliability: 15%.
- Fair booking distribution: 10%.

New listeners receive a separate probationary ranking treatment.

Do not fabricate customer feedback to initialise ratings.

## 11.3 Availability rules

- Heartbeat interval: 20 seconds while actively available.
- Availability expiry: 60 seconds without valid heartbeat.
- Incoming request acceptance window: 15 seconds.
- Initial matching timeout: 60 seconds.
- Trial-to-checkout reservation: 90 seconds.
- Only one active reservation or call per participant.

For the prototype, listeners must keep the application active while accepting instant bookings. Reliable background incoming-call behaviour is a separate platform integration requirement.

## 11.4 Concurrency

Use database transactions and appropriate locking.

Use PostgreSQL exclusion constraints for overlapping scheduled bookings.

Use partial unique indexes or equivalent transactional constraints for active reservations.

Never rely exclusively on client-side checks.

---

# 12. FREE TRIAL ENGINE

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-012/D-019:** trial listener compensation ₹8 per delivered trial; ≤ 20 new trials per IST day; ≤ 2 trials per verified customer; limits changeable only by authorised roles.**

- Two introductory trials per eligible verified customer.
- Duration: 180 connected seconds each.
- No payment method required.
- No automatic paid conversion.
- Second trial must use a different listener.
- Listener payout: ₹8 for a successfully delivered trial.
- Trial entitlement must be stored on the server.
- Reinstalling the app must not reset entitlement.
- Changing the device clock must not affect duration.

Define successful trial delivery as at least 120 connected seconds, or a shorter trial explicitly marked satisfactory by the customer.

Restore trial eligibility after verified technical failures when meaningful service was not delivered.

Abandoned and disputed trials require operational review where appropriate.

Do not encourage listeners to prolong or manipulate trial calls for compensation.

---

# 13. AUDIO CALLING ARCHITECTURE

Use LiveKit for one-to-one audio.

## 13.1 Room configuration

- One unique room per session.
- Maximum two service participants.
- Audio publishing enabled.
- Video and screen sharing disabled.
- Data-channel messaging disabled unless required for approved control signals.
- No public room discovery.
- Participant identities generated by the backend.
- No personal phone numbers in room metadata.

## 13.2 RTC tokens

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-008:** TTL 120 s, microphone only, no data, opaque identity; before issuing or refreshing, verify account, membership, eligibility, suspension, termination, consent and conflicting sessions. Hosted LiveKit Cloud must prove deleted sessions cannot be recreated with old credentials.**

Issue tokens through an authorised Edge Function.

Token requirements:

- Session-specific.
- Participant-specific.
- Short-lived.
- No room administration privileges.
- No unrestricted room access.
- Audio-only permissions.

The backend must verify account status, booking ownership, consent and session eligibility before issuing credentials.

## 13.3 Session states

```text
CREATED
CONSENT_PENDING
READY
CONNECTING
ACTIVE
RECONNECTING
ENDING
COMPLETED
FAILED
CANCELLED
EXPIRED
```

Only approved transitions are allowed.

## 13.4 Timer

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-002:** pg_cron (2 s) + `FOR UPDATE SKIP LOCKED` + pg_net + Edge Function + DeleteRoom, durable termination jobs with retry and reconciliation, no transaction held across network calls; required session fields and the 200-test hosted acceptance (p95 ≤ 3 s, p99 ≤ 5 s, > 10 s = incident). Countdown starts only after both joined, both consents valid, recording ready and server authorisation.**

The server is authoritative.

Start connected duration only after both participants have joined and the recording readiness requirement is satisfied.

Use verified RTC events and server timestamps.

Do not use the phone clock to determine payment or earnings.

Implement a durable server-side expiry mechanism capable of terminating expired RTC rooms.

A mobile countdown is only a visual representation.

A minute-level cron job alone is not sufficiently precise for a three-minute session. Implement and validate a supported deadline mechanism before enabling paid production calls.

## 13.5 Reconnection

- Allow up to 60 seconds for reconnection.
- Pause delivered-time accumulation while either participant is disconnected.
- Resume when both are connected.
- Maximum total reconnection grace: 120 seconds per session.
- End and reconcile when grace expires.
- Do not bill disconnected time.

Provider events may be delayed or delivered out of order. Reconcile using event IDs, timestamps and provider state.

---

# 14. CALL RECORDING AND CLOUDFLARE R2

This is a mandatory technical proof-of-concept before commercial launch.

## 14.1 Architecture

```text
Flutter Customer
       |
LiveKit Audio Room
       |
Flutter Listener
       |
LiveKit Server-side Egress
       |
Cloudflare R2 Private Storage
       |
Supabase Recording Metadata
       |
Cloudflare Worker Cleanup
       |
Restricted Safety Investigation
```

LiveKit handles audio communication and recording.

Cloudflare R2 stores completed recording objects.

Do not treat R2 as a recording engine.

## 14.2 Recording format

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-003:** **stereo** (not mono) Opus/Ogg, 48 kHz, explicit 32 kbps, RoomComposite audio-only — subject to the 30-conversation intelligibility test. **D-004:** composite only in V1; participant metadata is not speaker attribution.**

Preferred:

- Opus audio
- Ogg container
- Mono audio
- Target 32 kbps for combined recording

For stronger evidence attribution, evaluate separate participant tracks.

Use only formats actually supported by the selected LiveKit Egress configuration.

If the preferred format is unsupported, document the supported alternative, actual bitrate, storage implications and obtain approval before changing the production configuration.

## 14.3 Recording startup

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-009/D-016:** recording must be active before conversation audio is exchanged (media gate enforced by the SFU, not the UI); 15 s readiness timeout; on failure no charge, no trial consumption, exact message in `FOUNDER_DECISIONS_V2.md` §11. Mid-call failure: pause timer, one recovery, end + refund if it fails, record coverage gaps, never mark partial as full. Implementation finding F7 (`DECISIONS.md`).**

- Verify both consent records.
- Create the authorised RTC room.
- Start server-side recording.
- Confirm recording readiness.
- Enable the conversation and connected-time timer.

If recording is mandatory for the selected session and recording startup fails, do not silently allow an unrecorded paid call.

Offer retry, cancellation or refund as applicable.

## 14.4 Buckets

Create separate private buckets:

- `someone-call-recordings-dev`
- `someone-safety-evidence-dev`
- `someone-call-recordings-prod`
- `someone-safety-evidence-prod`

Do not create public bucket URLs.

Do not enable public R2 development URLs for sensitive recordings.

## 14.5 Object keys

```text
recordings/{year}/{month}/{day}/{session_uuid}/{recording_uuid}.ogg
evidence/{case_uuid}/{recording_uuid}.ogg
```

Never include customer names, email addresses, phone numbers or conversation topics in object keys.

## 14.6 Recording metadata

Store:

- Recording ID
- Session ID
- Provider egress ID
- Bucket identifier
- Object key
- Format
- Actual bitrate
- File size
- SHA-256 hash
- Consent policy version
- Recording start time
- Recording end time
- Upload completion time
- Expiry time
- Recording status
- Evidence hold status
- Investigation case ID, if applicable

Calculate and verify the integrity hash using a trusted server-side process.

Do not assume an S3 ETag is a SHA-256 hash.

## 14.7 Recording states

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-005:** states are RECORDING, FINALISING, UPLOADED, VERIFIED, PRESERVATION_PENDING, PRESERVED, **DELETION_CLAIMED, DELETION_COMMITTED**, DELETED, FAILED (DELETION_PENDING is superseded). See `RECORDING_LIFECYCLE.md`.**

```text
REQUESTED
STARTING
RECORDING
FINALISING
UPLOADED
VERIFIED
PRESERVATION_PENDING
PRESERVED
DELETION_PENDING
DELETED
FAILED
```

## 14.8 Retention

Normal recordings expire 24 hours after session completion.

Reported recordings are preserved for an initial 30 days, subject to investigation, lawful retention and approved legal holds.

Do not delete evidence under an active hold.

Do not prevent safety reports after recording expiry.

## 14.9 Scheduled deletion

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-005/D-006/D-007:** protocol claim → **confirm** → delete → verify → complete, expiring leases with unique fencing tokens, report + hold in one transaction, every attempt audited; Worker uses an R2 binding to the recordings bucket only; HMAC v2 authentication with key IDs and durable nonces.**

Implement a Cloudflare Worker with a scheduled trigger every five minutes.

The worker must:

1. Retrieve eligible expired recordings through an authenticated backend endpoint.
2. Atomically claim a deletion job.
3. Verify no active evidence hold.
4. Delete the authorised R2 object.
5. Verify deletion.
6. Update metadata.
7. Write an audit event.
8. Retry recoverable failures.

Design preservation and deletion as mutually exclusive transactional state transitions.

A safety report accepted before expiry must take precedence over deletion.

Do not use an unconditional bucket lifecycle rule that can destroy evidence pending preservation.

A lifecycle fallback may be configured only after evidence-race and recovery tests pass.

## 14.10 Evidence preservation

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-017:** mandatory chain-of-custody fields; trusted server-side SHA-256 (never the ETag); copy verified before the source is deleted.**

When a participant presses Safety Shield:

- Create a safety case immediately.
- Place an evidence hold on the recording.
- End the participant's call safely.
- Finalise the recording.
- Copy verified evidence to the restricted evidence bucket.
- Verify the copied object and hash.
- Mark evidence preserved.
- Record the chain of custody.
- Delete the temporary copy only after preservation succeeds.

If the recording is not yet uploaded, retain the hold and preserve it when finalisation completes.

If recording fails, disclose that audio evidence is unavailable. Preserve other authorised metadata and accept the complaint.

## 14.11 Evidence access

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-017:** investigators need MFA and a valid case reference; every playback authorisation and attempt is audited; support agents can never listen.**

Only authorised SAFETY personnel may request playback.

Require MFA and an investigation reference.

Use a restricted playback endpoint or very short-lived signed URLs.

Signed URL expiry: maximum 60 seconds for initiating access, with playback behaviour validated.

Record every access attempt.

Do not allow ordinary support staff to access recordings.

Do not provide unrestricted bulk downloads.

## 14.12 Cost controls

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-015:** R2 warning 7 GB, **critical 8 GB** (was 9 GB), stop new recorded sessions when *projected* usage (incl. reservations, pending uploads, evidence, failed cleanup, other usage) would reach 9 GB; reserve storage before accepting a session. LiveKit warn 70 %, escalate 85 %, stop at projected 95 %. ₹0 unapproved spend; ₹1,000/month pilot contingency proposed only.**

Track:

- Stored bytes
- Estimated daily peak storage
- Recording minutes
- Write operations
- Read operations
- Preserved evidence volume
- Failed deletion jobs

Initial internal R2 storage warning: 7 GB.

Critical warning: 9 GB.

Stop new recorded bookings at the approved hard operational threshold unless the founder explicitly increases the budget.

Never delete evidence prematurely to save money.

These thresholds are application controls, not guaranteed Cloudflare billing caps.

---

# 15. PAYMENT SYSTEM

Use Razorpay only after merchant onboarding and marketplace settlement eligibility are confirmed.

Do not enable live payments until app store payment-policy requirements and Indian tax treatment are reviewed.

## 15.1 Prices in integer paise

| Package | Seconds | Amount in paise |
|---|---:|---:|
| TEN_MIN | 600 | 4900 |
| FIFTEEN_MIN | 900 | 7900 |
| THIRTY_MIN | 1800 | 14900 |
| SIXTY_MIN | 3600 | 29900 |

No floating-point currency calculations.

## 15.2 Revenue share

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-012:** round half up: `listener_payout_paise = floor((eligible × 65 + 50) / 100)`, remainder to platform; refunds via reversal entries.**

Initial commercial assumption:

- Listener: 65%.
- Platform: 35%.

Calculate amounts using integer arithmetic.

Round listener payout to the nearest paise using a documented deterministic rule.

Assign the remainder to the platform.

Tax, processing fees and settlement rules must be separately represented.

Do not treat the entire customer payment as platform revenue.

## 15.3 Payment flow

1. Customer selects a package.
2. Backend validates price and booking.
3. Backend creates an internal payment order.
4. Backend creates Razorpay order.
5. Customer opens official checkout.
6. Provider processes payment.
7. Backend verifies signature and provider payment status.
8. Signed webhook is processed idempotently.
9. Payment is reconciled.
10. Paid session is authorised.
11. Financial ledger is updated.
12. Listener earnings are recognised after service delivery.

Never trust a client-side payment-success callback alone.

## 15.4 Payment states

```text
CREATED
PENDING
AUTHORISED
CAPTURED
FAILED
EXPIRED
REFUND_PENDING
PARTIALLY_REFUNDED
REFUNDED
DISPUTED
```

Handle duplicate, delayed and out-of-order webhooks.

A payment captured after reservation expiry must enter a refund or explicitly accepted rebooking workflow.

## 15.5 Refund policy

- Listener no-show: full refund.
- Duplicate payment: refund duplicate charge.
- Payment captured without service: full refund or customer-approved rebooking.
- Verified technical interruption: refund undelivered portion.
- Poor listening quality: human review.
- Threats or scams: safety investigation and refund review.
- Voluntary early termination: apply approved cancellation policy.

For technical partial refunds:

```text
refund_paise =
floor(original_price_paise *
undelivered_seconds /
purchased_seconds)
```

The final refund cannot exceed the unrefunded captured amount.

Do not apply this formula to quality or safety disputes automatically.

## 15.6 Listener earnings

- Completed eligible trial: 800 paise.
- Paid session: approved share of delivered service.
- Disputed earnings: pending review.
- Settlement: approved provider-managed process.
- No customer-facing stored-value wallet.

Use an append-only double-entry ledger.

Every journal transaction must balance.

Do not delete financial history to correct mistakes. Create reversal entries.

---

# 16. QUALITY MANAGEMENT

## 16.1 Listener Quality Score

Calculate:

```text
LQS =
customer_satisfaction * 0.35 +
mystery_call_score * 0.25 +
professional_behaviour * 0.20 +
reliability * 0.10 +
training_score * 0.10
```

All component scores are normalised to 0–100.

Use actual assessment data.

If required data is missing, display Insufficient assessment data and retain probation status.

## 16.2 Score bands

- 90–100: premium eligibility review.
- 80–89: active.
- 70–79: coaching required.
- 60–69: restriction review.
- Below 60: suspension review.

Do not automatically permanently suspend someone based solely on numerical scores.

Serious safety incidents override ordinary quality ranking.

## 16.3 Mystery calls

Minimum target: two assessments per active listener per month.

Use synthetic scenarios.

Evaluate:

- Attention
- Empathy
- Interruptions
- Professional boundaries
- Respect
- External payment solicitation
- Manipulative upselling
- Appropriate escalation

Routine customer recordings must not be accessed for unrelated quality surveillance.

## 16.4 Feel Heard Guarantee

Customers can request a review if the listener was inattentive, disrespectful or failed to deliver the promised service.

The guarantee does not promise a specific emotional or medical outcome.

---

# 17. TRUST AND SAFETY

Both customers and listeners must have equal access to reporting and blocking.

## 17.1 Safety Shield

During a call, display a clearly accessible Safety Shield button.

On activation:

1. Initiate immediate evidence preservation.
2. Safely disconnect the reporting participant.
3. Create a preliminary case.
4. Prevent future matching between participants.
5. Open the report form.
6. Notify the safety operations queue.

Do not require the user to complete a lengthy form before leaving an unsafe conversation.

If the network is unavailable, end locally, retain a pending report request securely and retry when possible. Clearly disclose whether evidence preservation has been confirmed.

## 17.2 Severity levels

- P0: immediate danger or serious exploitation.
- P1: threats, harassment, blackmail or financial solicitation.
- P2: inappropriate behaviour or service quality.
- P3: general support.

## 17.3 Response targets

During staffed service hours:

- P0: 5 minutes.
- P1: 15 minutes.
- P2: 4 hours.
- P3: one business day.

Do not advertise these targets until staffing can support them.

The application is not an emergency response service.

## 17.4 Investigation states

```text
OPEN
TRIAGED
UNDER_INVESTIGATION
AWAITING_INFORMATION
RESOLVED
APPEALED
CLOSED
```

Record investigator, evidence, reasoning, action and timestamps.

Support fair appeals.

Do not assume a complaint proves guilt.

---

# 18. DATABASE SPECIFICATION

Use UUID primary keys unless a justified technical exception is documented.

Use `timestamptz` for timestamps.

Store UTC and display Asia/Kolkata where relevant.

Use foreign keys, check constraints, unique constraints and appropriate indexes.

## 18.1 Core tables and fields

### profiles

- id: UUID referencing auth.users
- display_name: text
- date_of_birth: date, restricted access
- locale: text
- status: enum
- created_at: timestamptz
- updated_at: timestamptz

### role_assignments

- id
- user_id
- role
- granted_by
- granted_at
- revoked_at

### customer_preferences

- user_id
- preferred_language
- listener_gender_preference
- updated_at

### listener_profiles

- user_id
- public_display_name
- approved_bio
- approval_status
- verification_status
- probation_status
- quality_score
- completed_session_count
- created_at
- updated_at

### listener_languages

- listener_id
- language_code
- proficiency
- approved_at

### listener_topics

- listener_id
- topic_code
- approved_at

### verification_records

- id
- user_id
- verification_type
- status
- reviewer_id
- provider_reference
- verified_at
- expires_at

Avoid storing raw identity documents unless explicitly approved.

### training_modules

- id
- title
- content
- version
- mandatory
- active

### training_results

- id
- listener_id
- module_id
- score
- passed
- completed_at

### listener_availability

- listener_id
- state
- heartbeat_at
- updated_at

### availability_slots

- id
- listener_id
- starts_at
- ends_at
- status

### matching_requests

- id
- customer_id
- language_code
- topic_code
- preference
- requested_seconds
- state
- expires_at
- created_at

### reservations

- id
- matching_request_id
- customer_id
- listener_id
- state
- starts_at
- ends_at
- expires_at

### pricing_packages

- id
- code
- duration_seconds
- amount_paise
- currency
- version
- active
- effective_from

### bookings

- id
- customer_id
- listener_id
- reservation_id
- package_id
- package_version
- booked_amount_paise
- purchased_seconds
- scheduled_at
- status
- created_at

### trial_entitlements

- customer_id
- total_allowance
- consumed_count
- updated_at

### sessions

- id
- booking_id, nullable for trial
- customer_id
- listener_id
- session_type
- room_name
- state
- allowed_seconds
- delivered_seconds
- started_at
- ended_at
- termination_reason

### session_segments

- id
- session_id
- connected_at
- disconnected_at
- delivered_seconds

### session_events

- id
- session_id
- provider_event_id
- event_type
- occurred_at
- received_at

### consent_records

- id
- user_id
- session_id
- purpose
- policy_version
- decision
- recorded_at
- withdrawn_at

### payment_orders

- id
- booking_id
- provider_order_id
- amount_paise
- currency
- status
- idempotency_key
- created_at

### payment_transactions

- id
- order_id
- provider_payment_id
- captured_amount_paise
- status
- captured_at

### ledger_accounts

- id
- owner_id
- account_type
- currency

### ledger_journals

- id
- reference_type
- reference_id
- idempotency_key
- created_at

### ledger_entries

- id
- journal_id
- account_id
- debit_paise
- credit_paise

### refunds

- id
- payment_id
- amount_paise
- reason
- status
- provider_refund_id
- reviewed_by
- created_at

### settlements

- id
- listener_id
- amount_paise
- provider_reference
- status
- created_at
- settled_at

### feedback

- id
- session_id
- customer_id
- overall_rating
- felt_heard
- attention_score
- respect_score
- comfort_score
- optional_comment
- created_at

### quality_assessments

- id
- listener_id
- reviewer_id
- assessment_type
- score
- notes
- created_at

### quality_score_history

- id
- listener_id
- score
- calculation_version
- calculated_at

### saved_listeners

- customer_id
- listener_id
- created_at

### blocked_relationships

- blocker_id
- blocked_id
- created_at

### call_recordings

Use the recording metadata specification in Section 14.

### safety_reports

- id
- session_id
- reporter_id
- reported_user_id
- category
- severity
- description
- status
- assigned_officer_id
- created_at
- resolved_at

### evidence_holds

- id
- recording_id
- safety_report_id
- reason
- active
- created_at
- released_at
- released_by

### evidence_access_logs

- id
- recording_id
- actor_id
- case_id
- action
- accessed_at

### support_tickets

- id
- user_id
- booking_id
- category
- description
- status
- created_at

### device_tokens

- id
- user_id
- platform
- token
- active
- updated_at

### notifications

- id
- user_id
- notification_type
- reference_id
- delivery_status
- created_at

### webhook_events

- id
- provider
- provider_event_id
- payload_hash
- processing_status
- received_at
- processed_at

### jobs

- id
- job_type
- reference_id
- status
- run_after
- attempt_count
- last_error_code

### audit_logs

- id
- actor_id
- action
- resource_type
- resource_id
- request_id
- created_at

### feature_flags

- key
- enabled
- updated_by
- updated_at

### analytics_events

- id
- pseudonymous_user_id
- event_name
- allowed_properties
- created_at

### account_deletion_requests

- id
- user_id
- status
- requested_at
- completed_at

### policy_versions

- id
- policy_type
- version
- content_hash
- effective_at

## 18.2 Database invariants

- No negative monetary amounts.
- No overlapping listener bookings.
- No simultaneous active sessions for a participant.
- No duplicate provider payment IDs.
- No duplicate processed provider event IDs.
- No refund exceeding captured payment.
- No unauthorised listener activation.
- No recording without required consent.
- No evidence deletion under active hold.
- No unbalanced financial journal.
- No client modification of authoritative prices.
- No client modification of earnings or quality scores.

---

# 19. ROW LEVEL SECURITY

Enable RLS on all exposed application tables.

Default deny.

Customer access:

- Own profile.
- Own preferences.
- Own bookings.
- Own session metadata.
- Own payments.
- Own refunds.
- Own support tickets.
- Own saved listeners.
- Approved public listener information.

Listener access:

- Own listener profile.
- Own availability.
- Own assigned bookings.
- Own session metadata.
- Own earnings.
- Own quality results.
- Own support tickets.

Do not expose customer contact details or private profile information to listeners.

Expose public listener information through a restricted view or authorised function.

Financial ledger writes, trial consumption, matching reservations, role assignments, recording access and evidence preservation must be server-controlled.

The Supabase service-role key must never be present in Flutter, browser JavaScript or public repository files.

Test every RLS policy with anonymous, customer, listener and administrative identities.

---

# 20. BACKEND FUNCTION CONTRACTS

> **Amended by Founder Decision PRD v2.0 (approved 2026-12-13), D-005/Q3:** adds `confirm-cleanup-job` (between `claim-cleanup-jobs` and `complete-cleanup-job`); cleanup endpoints take a fencing token.**

Implement the following Supabase Edge Functions.

Use authenticated requests unless explicitly designated as a signed provider webhook.

Use Zod or equivalent explicit schema validation.

| Function | Purpose |
|---|---|
| create-matching-request | Validate and initiate matching |
| cancel-matching-request | Cancel and release reservation |
| accept-reservation | Listener accepts request |
| decline-reservation | Listener declines |
| update-availability | Update listener availability |
| create-booking | Create authoritative booking |
| cancel-booking | Apply cancellation rules |
| check-trial-eligibility | Return server eligibility |
| start-trial | Consume entitlement transactionally |
| record-consent | Store session-specific consent |
| issue-rtc-token | Issue scoped LiveKit token |
| start-recording | Start authorised Egress |
| end-session | Terminate and reconcile session |
| rtc-webhook | Verify and process RTC events |
| create-payment-order | Create authoritative payment |
| verify-payment | Verify provider transaction |
| payment-webhook | Process signed payment events |
| request-refund | Create refund request |
| process-refund | Authorised refund execution |
| submit-feedback | Validate session feedback |
| save-listener | Save preferred listener |
| block-user | Prevent future matching |
| create-safety-report | Create case and evidence hold |
| preserve-recording | Preserve verified evidence |
| request-evidence-playback | Authorised recording access |
| claim-cleanup-jobs | Return authorised deletion jobs |
| complete-cleanup-job | Record deletion result |
| reconcile-payments | Reconcile provider state |
| calculate-listener-quality | Update quality score |
| request-account-deletion | Initiate deletion workflow |
| admin-action | Permission-controlled admin operations |

## 20.1 Standard response format

```json
{
  "success": true,
  "data": {},
  "requestId": "uuid"
}
```

Error format:

```json
{
  "success": false,
  "error": {
    "code": "LISTENER_UNAVAILABLE",
    "message": "This listener is no longer available.",
    "retryable": true
  },
  "requestId": "uuid"
}
```

Never return raw database errors or stack traces.

Use appropriate HTTP status codes.

## 20.2 Idempotency

Require idempotency keys for:

- Booking creation
- Trial start
- Payment creation
- Refund execution
- Safety report initiation
- Financial settlement
- Recording startup

Repeated requests must not create duplicate financial or service effects.

---

# 21. ADMIN DASHBOARD

Use React, TypeScript, Vite, Tailwind and shadcn/ui.

Desktop-first, responsive web interface.

Left sidebar:

- Overview
- Customers
- Listeners
- Applications
- Training
- Live Sessions
- Bookings
- Payments
- Refunds
- Settlements
- Quality
- Safety
- Support
- Storage
- Analytics
- Settings
- Audit Logs

## 21.1 Overview metrics

- Registered customers
- Approved listeners
- Available listeners
- Active calls
- Completed trials
- Paid bookings
- Trial conversion
- Gross booking value
- Platform gross revenue
- Refund amounts
- Open safety cases
- Recording storage usage

Use actual database results.

Do not populate production with demonstration metrics.

## 21.2 Listener administration

- Review applications.
- Verify identity status.
- Schedule interviews.
- Approve training.
- Activate or restrict listeners.
- Review quality assessments.
- Record coaching.
- Process appeals.

## 21.3 Safety administration

- Case queue by severity.
- Evidence availability.
- Restricted playback.
- Investigation notes.
- Account restrictions.
- Resolution.
- Appeals.
- Evidence retention controls.

## 21.4 Finance administration

- Captured payments.
- Pending payments.
- Refunds.
- Ledger reconciliation.
- Listener earnings.
- Settlements.
- Discrepancy alerts.

High-risk financial adjustments require approval controls.

## 21.5 Emergency switches

Implement feature flags for:

- Registration
- Free trials
- Instant matching
- Scheduled bookings
- Paid checkout
- New audio sessions
- New recordings
- Settlements
- Maintenance mode

Emergency switches must not erase existing customer entitlements or evidence.

---

# 22. NOTIFICATIONS

Use FCM for mobile notifications.

Notification types:

- Listener request
- Booking confirmation
- Booking reminder
- Payment confirmation
- Refund update
- Listener approval
- Settlement update
- Safety case update

Do not include conversation topics, private disclosures or sensitive investigation details in lock-screen notifications.

Scheduled booking reminders: 15 minutes and 2 minutes before the appointment.

Use server state as authoritative. Push delivery is not guaranteed.

---

# 23. SECURITY REQUIREMENTS

Implement:

- TLS transport.
- Secure mobile credential storage.
- Server-side authorisation.
- RLS.
- Input validation.
- Rate limiting.
- Webhook signature verification.
- Replay protection.
- Idempotency.
- Private object storage.
- Short-lived RTC credentials.
- Restricted evidence access.
- Admin MFA.
- Audit logging.
- Dependency scanning.
- Secret scanning.
- Environment isolation.
- Sensitive log redaction.
- Secure account deletion.
- Backup and recovery procedures.

Never log:

- Passwords
- OTPs
- Access tokens
- Refresh tokens
- Payment credentials
- Private conversation content
- Raw identity documents
- Recording URLs
- R2 credentials

Do not advertise end-to-end encryption unless the actual recording and communication architecture supports and verifies that claim.

---

# 24. PRIVACY AND LEGAL RELEASE GATES

Commercial release is blocked until qualified review confirms:

- Applicable Indian data protection obligations.
- Recording consent and lawful processing.
- Retention and evidence preservation.
- Cross-border data processing.
- Age assurance.
- Listener contractual classification.
- Consumer protection and refund policies.
- Payment-provider eligibility.
- Marketplace settlement requirements.
- GST and applicable tax treatment.
- App store payment requirements.
- Cybersecurity reporting obligations.
- Grievance handling.
- Non-clinical service positioning.

Do not generate fictional legal approval.

Create clearly labelled draft policy documents for founder and legal review.

---

# 25. ENVIRONMENT VARIABLES

Create `.env.example` with placeholder values only.

Public mobile/admin configuration:

```text
SUPABASE_URL=
SUPABASE_ANON_KEY=
LIVEKIT_URL=
RAZORPAY_KEY_ID=
APP_ENV=
```

Server-only secrets:

```text
SUPABASE_SERVICE_ROLE_KEY=
LIVEKIT_API_KEY=
LIVEKIT_API_SECRET=
RAZORPAY_KEY_SECRET=
RAZORPAY_WEBHOOK_SECRET=
R2_ACCOUNT_ID=
R2_ACCESS_KEY_ID=
R2_SECRET_ACCESS_KEY=
R2_RECORDINGS_BUCKET=
R2_EVIDENCE_BUCKET=
R2_ENDPOINT=
WORKER_BACKEND_SECRET=
FCM_SERVICE_ACCOUNT_JSON=
```

Use environment-specific credentials.

Never commit actual values.

Use separate scoped credentials for recording writes, cleanup and evidence playback wherever supported.

---

# 26. DEVELOPMENT AND TESTING MODES

Create provider interfaces for:

- RTC
- Recording
- Object storage
- Payments
- Notifications

Implement:

- Local fake providers for automated tests.
- Sandbox integrations for development.
- Real providers for approved production environments.

Production builds must fail configuration validation if a fake provider is selected.

All fake responses must be clearly labelled in development UI.

Use synthetic accounts and synthetic conversations for testing.

Never use real private conversations in automated test fixtures.

---

# 27. MASTER TEST PLAN

Create automated and manual tests for the following.

## Authentication

- Valid registration.
- Invalid registration.
- Underage user.
- Unverified account.
- Expired session.
- Suspended account.
- Role escalation attempt.
- Account deletion.

## Matching

- Eligible listener found.
- No eligible listener.
- Stale availability.
- Listener rejection.
- Expired reservation.
- Concurrent acceptance.
- Double booking.
- Blocked relationship.
- Language mismatch.
- Scheduled overlap.

## Free trials

- First trial.
- Second trial.
- Third trial rejected.
- Different listener requirement.
- Reinstall does not reset eligibility.
- Device clock manipulation.
- Concurrent trial requests.
- Technical failure restoration.
- Correct ₹8 payout.
- No automatic charge.

## Calling

- Successful connection.
- Only one participant connected.
- Microphone denied.
- Speaker switching.
- Bluetooth.
- Backgrounding.
- Screen lock.
- Incoming phone call.
- Wi-Fi to mobile data.
- Weak network.
- Both participants disconnect.
- Application terminated.
- Reconnection timeout.
- Server-authoritative expiry.
- Unauthorised room access.
- Duplicate RTC events.
- Out-of-order RTC events.

## Recording

- Both participants consent.
- Customer declines.
- Listener declines.
- Recording startup failure.
- Recording interrupted.
- Upload failure.
- Duplicate Egress event.
- Correct object key.
- Private bucket access.
- Hash verification.
- Normal expiry.
- Cleanup retry.
- Evidence hold.
- Report during upload.
- Report during deletion race.
- Evidence copy failure.
- Evidence playback authorisation.
- Expired signed URL.
- Unauthorised support access.
- Storage threshold reached.

## Payments

- Successful sandbox payment.
- Failed payment.
- Pending payment.
- Invalid signature.
- Client price manipulation.
- Duplicate webhook.
- Delayed webhook.
- Duplicate payment.
- Payment after reservation expiry.
- Full refund.
- Partial refund.
- Excess refund rejected.
- Ledger balance.
- Settlement reconciliation.

## Safety

- Customer reports listener.
- Listener reports customer.
- Report during active call.
- Report after call.
- Report after recording expiry.
- Evidence preservation.
- Offline report recovery.
- Future matching blocked.
- Temporary restriction.
- Appeal.
- Audit trail.

## UI

- Small Android screen.
- Large Android screen.
- Supported iPhone screen.
- Large accessibility text.
- Screen reader.
- Offline state.
- Loading state.
- Empty state.
- Error recovery.
- Back navigation.
- Interrupted checkout.

## Security

- Anonymous protected access.
- Cross-account data access.
- Client role manipulation.
- SQL injection.
- Stored XSS in admin.
- Webhook replay.
- Secret leakage.
- Unauthorised recording access.
- Financial data modification.
- Rate-limit enforcement.

---

# 28. PERFORMANCE TARGETS

Initial pilot targets:

- 100 concurrent connected application users.
- 20 concurrent audio calls.
- 95% successful call connection.
- Matching within 60 seconds when eligible supply exists.
- Standard API p95 below 500 ms under pilot load.
- No duplicate bookings.
- No unexplained ledger discrepancies.
- No unauthorised recording access.
- No unresolved critical security defects.

Do not claim targets are achieved without measured results.

Run load tests only against authorised local or staging infrastructure within approved usage limits.

---

# 29. CI/CD

GitHub Actions workflows:

1. Flutter formatting and static analysis.
2. Flutter unit and widget tests.
3. Admin linting and type checking.
4. Admin unit tests.
5. Admin build.
6. Database migration validation.
7. pgTAP tests.
8. Edge Function tests.
9. Secret scanning.
10. Dependency vulnerability scanning.
11. Integration tests where infrastructure is available.

Pull requests must pass required checks.

Production deployment requires manual approval.

Do not publish mobile applications automatically.

---

# 30. IMPLEMENTATION PHASES

## Phase 0 — Repository and feasibility

- Inspect environment.
- Create documentation.
- Initialise repository.
- Verify toolchain.
- Confirm vendor pricing and terms.
- Build LiveKit audio proof-of-concept.
- Build Egress-to-R2 proof-of-concept.
- Verify recording format and file size.
- Verify server-authoritative call expiry mechanism.
- Verify private recording access.
- Test automatic deletion.

Do not proceed to real recorded customer calls until feasibility is established.

## Phase 1 — Application foundation

- Flutter project.
- React admin project.
- Design system.
- Navigation.
- Local Supabase.
- Database migrations.
- Authentication.
- Role-based access.
- RLS tests.

## Phase 2 — Listener marketplace

- Listener applications.
- Admin verification.
- Training.
- Approval.
- Availability.
- Customer preferences.
- Matching.
- Reservations.
- Scheduled slots.

## Phase 3 — Audio sessions

- RTC provider interface.
- LiveKit integration.
- Consent.
- Session state machine.
- Server timer.
- Free trials.
- Reconnection.
- Session reconciliation.

## Phase 4 — Recording and safety

- LiveKit Egress.
- R2 integration.
- Recording metadata.
- Evidence holds.
- Safety Shield.
- Recording cleanup Worker.
- Restricted playback.
- Safety dashboard.
- Evidence integrity tests.

## Phase 5 — Payments

- Pricing packages.
- Razorpay sandbox.
- Payment orders.
- Signature verification.
- Webhooks.
- Financial ledger.
- Refunds.
- Listener earnings.
- Settlement tracking.

## Phase 6 — Quality and experience

- Feedback.
- Quality scores.
- Mystery assessments.
- Saved listeners.
- Booking history.
- Notifications.
- Support.
- Account settings.
- Analytics.

## Phase 7 — Hardening

- Complete regression suite.
- RLS verification.
- Security scanning.
- Real-device tests.
- Load tests.
- Recording failure tests.
- Financial reconciliation.
- Backup and recovery validation.
- Accessibility review.

## Phase 8 — Controlled pilot preparation

- Production configuration checklist.
- Founder approvals.
- Vendor account readiness.
- Legal and privacy approval.
- Safety staffing.
- Listener recruitment.
- Store submission preparation.
- Deployment and rollback instructions.

Stop before production launch until explicitly authorised.

---

# 31. DEFINITION OF DONE

A feature is complete only when:

- Requirements are implemented.
- Loading and error states exist.
- Access controls are verified.
- Automated tests pass.
- Relevant manual tests are documented.
- No secrets are exposed.
- Database migrations are reproducible.
- Documentation is updated.
- Known limitations are disclosed.

A screen rendering successfully does not mean its underlying feature is complete.

---

# 32. FINAL DELIVERABLES

Deliver:

- Complete Flutter source code.
- Android build instructions.
- iOS build instructions.
- Complete React admin source code.
- Supabase migrations.
- RLS policies.
- Edge Functions.
- Cloudflare Worker source.
- Provider integration code.
- Environment templates.
- Automated test suite.
- Seed data.
- CI workflows.
- Architecture diagrams.
- API contracts.
- Database documentation.
- Security documentation.
- Recording lifecycle documentation.
- Payment reconciliation documentation.
- Deployment instructions.
- Backup and recovery instructions.
- Known limitations.
- Production readiness checklist.

All production accounts must remain under founder control.

---

# 33. PROGRESS REPORTING FORMAT

After each implementation phase, report:

1. Phase completed.
2. Files created.
3. Files modified.
4. Features implemented.
5. Commands executed.
6. Tests passed.
7. Tests failed.
8. Security concerns.
9. Remaining blockers.
10. External credentials required.
11. Estimated infrastructure expenditure.
12. Next implementation phase.

Update `docs/PROGRESS.md`.

Never conceal failed tests.

---

# 34. FIRST EXECUTION INSTRUCTION

Begin with Phase 0 only.

Inspect the environment and repository.

Do not deploy infrastructure, create billable resources or start building unrelated features.

Create the persistent project documentation and implementation plan.

Identify which tools are installed and which require installation.

Identify the exact LiveKit recording, R2 compatibility and session-expiry feasibility requirements.

Implement local proof-of-concept code where possible.

List external credentials and founder approvals required.

After Phase 0, present the evidence, test results, remaining blockers and proposed next actions.

Do not proceed to Phase 1 until the founder approves the Phase 0 results.

The final goal is a secure, maintainable, functioning human-listening marketplace, not a superficial demonstration.

END OF MASTER PRD.
