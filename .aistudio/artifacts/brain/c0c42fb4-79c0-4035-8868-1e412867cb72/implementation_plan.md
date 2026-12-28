# Multi-Email Access Management for LedgerSheet

Add an in-app **Team & Email Access** manager inside Settings so the primary business owner (`dapoojary9@gmail.com`) can grant or revoke Google Sign-In access for additional email IDs without editing code or rebuilding the desktop `.exe`, while keeping all authorized accounts synced to the same shared accounting ledger.

---

### User Review & Critical Decisions

> [!IMPORTANT]
> **Confirmed Choices from Clarification**
> - **Management UI**: Authorized emails are added and removed directly inside the Settings page.
> - **Permissions**: Additional emails get full access to the shared accounting workbook (invoices, expenses, inventory, customers, vendors, reports, and print/PDF), while **only the primary owner** can add or remove authorized emails.
> - **Shared Ledger**: All authorized emails read and edit the same live business data across Windows PC, tablet, and Android devices.

> [!NOTE]
> **Google Sheets Sharing Reminder**: Adding an email ID in LedgerSheet grants access to your LedgerSheet app and local/hosted database. If you also want that second Gmail account to push or pull data from your backup **Google Sheet**, remember to share that spreadsheet with the second Gmail address (as Editor) inside Google Sheets.

---

### 1. Overview & Core Concept

- **What It Does**: Replaces the single-email gate with an owner-managed allowlist stored and enforced on the server. The primary owner remains permanent and cannot be removed, while any added Google email can sign in with Google to work on the shared ledger in real time.
- **Target Audience**: Business owner (`dapoojary9@gmail.com`) granting trusted partner, accountant, or secondary-account access across desktop and mobile devices.
- **Key Value**: Zero-downtime access management directly from the UI—no environment edits, no code changes, and no `.exe` rebuild required when adding or revoking an account.

---

### 2. User Experience & Visual Design

- **Key User Flows**:
  1. **Adding an Email (Primary Owner)**:
     - Owner navigates to **Settings → Authorized Email Access**.
     - Enters a Gmail/Google Workspace address (e.g., `partner@gmail.com`) and clicks **Add Access**.
     - Client validates email format, server normalizes/saves it, and the address appears immediately in the clean list showing **Full Ledger Access** and a **Remove** action.
  2. **Signing In as an Added Account**:
     - The second user opens LedgerSheet (Windows `.exe`, tablet, or Android PWA) and clicks **Continue with Google**.
     - Server verifies their Google Firebase ID token and verified email against `PRIMARY_OWNER_EMAIL` or the dynamic allowlist, unlocking the shared workbook immediately.
  3. **Revoking Access (Primary Owner)**:
     - Owner clicks **Remove** beside an added email.
     - Server removes the email, closes any active live-sync socket sessions belonging to that email, and blocks future API requests from that account with `403`.
  4. **Non-Primary User Viewing Settings**:
     - Additional authorized users can update business/invoice settings normally, while the **Authorized Email Access** panel displays who owns access control without exposing add/remove mutations.

- **Visual Identity & Styling**:
  - Follows LedgerSheet's crisp, single-elevation SaaS aesthetic (`bg-white`, `border border-slate-200`, cool slate neutrals `#0F172A` / `#64748B`, and teal `#0F766E` primary actions).
  - Clean unboxed rows separated by hairline dividers (`border-t border-slate-100`) — no nested card-within-card boxes, no decorative pill badges, and monospace email/timestamp alignment.
  - Inline validation, empty state ("Only the primary owner currently has access"), and immediate success/error banners.

---

### 3. Key Product Decisions & Trade-Offs

- **Decision 1: Separate Owner-Only Access Endpoints vs. General Settings Mutation**
  - *Chosen Approach*: Expose dedicated owner-only endpoints for listing, adding, and removing authorized emails, and strip the allowlist field from general settings updates and bulk imports.
  - *Why*: Because additional users have full ledger editing rights (including invoice/company settings), isolating user management prevents an added user from modifying the allowlist or adding unauthorized third parties.
  - *Alternatives Considered*: Storing emails inside general settings updates—rejected to preserve a strict privilege boundary.

- **Decision 2: Immutable Primary Owner Anchor**
  - *Chosen Approach*: Keep `dapoojary9@gmail.com` (or `ALLOWED_OWNER_EMAIL`) anchored on the server as the non-removable Primary Owner, while persisting extra emails in the server ledger store.
  - *Why*: Guarantees the business owner can never accidentally lock themselves out and ensures immediate live updates without restarting the server.

---

### 4. Technical Architecture & Data Strategy *(Technical Reference)*

```
┌─────────────────────────────────────────────────────────────────────────┐
│  Client App (Primary Owner or Added Email via Google Sign-In)           │
│                                                                         │
│  ┌──────────────────────┐   ┌────────────────────────────────────────┐  │
│  │ AuthGate / Handoff   │   │ Settings View                          │  │
│  │ - Google Sign-In     │   │ - Primary Owner: Add / Remove Emails   │  │
│  │ - Session Role Check │   │ - Added User: Read-Only Owner Notice   │  │
│  └──────────┬───────────┘   └──────────────────┬─────────────────────┘  │
└─────────────┼──────────────────────────────────┼────────────────────────┘
              │ Bearer Firebase ID Token         │ Owner-Only Access API
              ▼                                  ▼
┌─────────────────────────────────────────────────────────────────────────┐
│  Express + WebSocket Server                                             │
│                                                                         │
│  1. Verify RS256 Firebase Token + Verified Email                        │
│  2. Check: email === PRIMARY_OWNER || email in authorizedEmails         │
│  3. Session Info: { authorized, email, isPrimaryOwner, authorizedEmails }│
│  4. Access Endpoints (Primary Owner Only):                              │
│     • GET / POST / DELETE authorized emails                             │
│     • On remove: terminate active WebSockets matching revoked email     │
│  5. Settings / Restore Endpoints:                                       │
│     • Preserve authorizedEmails against non-owner overwrites            │
└─────────────────────────────────────────────────────────────────────────┘
```

- **Data Model & State**:
  - `BusinessSettings` stores `authorizedEmails?: string[]` (persisted cleanly inside the server workbook file and portable JSON backups).
  - `/api/auth/session` returns `{ authorized, email, isPrimaryOwner, primaryOwnerEmail }` so client views know whether the signed-in user holds primary-owner user-management privileges.
- **Interactive Component & State Mapping**:
  - `SettingsView` receives `isPrimaryOwner`, `primaryOwnerEmail`, `authorizedEmails`, and working `onAddAuthorizedEmail` / `onRemoveAuthorizedEmail` handlers backed by authenticated REST calls.
  - `App` wires those handlers to the realtime client state and updates offline fallback verification to remember previously verified accounts safely without hardcoding a single email.
- **Verified Security Safeguards**:
  - All API routes and WebSocket upgrades verify signed Google Firebase ID tokens with `email_verified === true` against the server allowlist.
  - Adding, removing, or restoring the email allowlist is enforced server-side strictly for the primary owner, blocking privilege escalation via general settings or import routes.
  - Revoking an email immediately closes its live WebSocket sessions and rejects subsequent requests with HTTP `403`.
