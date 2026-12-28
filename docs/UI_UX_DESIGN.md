# StudyFlow — UI/UX design guide

**Design reference:** [`docs/design/StudyFlow_Prototype_V1.2.html`](design/StudyFlow_Prototype_V1.2.html). Open it in a desktop browser (it is self-contained; fonts are bundled, keep the license comment at the top unchanged). It is the approved V1.2 interactive prototype with **simulated date and mock logic** — use it for layout, hierarchy, spacing, colour and flows, **not** as code to port. SHA-256 of the committed copy: `b9f1e2019dced7a0da40532c679517c383b5ede66dba64235d46c78482de27b3`.

Direction: *Modern Academic Dashboard*. Material 3, Android first, responsive phone layouts.

## Navigation
- Five persistent bottom tabs (Material 3 `NavigationBar` + `IndexedStack` to keep tab state): **Home · Courses · Tasks · Calendar · Planner**.
- Secondary screens are pushed with `Navigator` from the relevant tab or from Profile/Settings. No extra routing package unless approved in `DECISIONS.md`.
- Auth gate decides between auth flow (S01–S03), first-time setup (S04) and the tab shell (SF-007, SF-009, SF-034).

## Screen inventory (27 views; not necessarily separate routes)
| ID | Screen | Reached from | Module / owner role | Main tasks |
|---|---|---|---|---|
| S01 | Splash | app start | Auth — M1 | SF-007, SF-009 |
| S02 | Login | S01 | Auth — M1 | SF-009 |
| S03 | Register | S02 | Auth — M1 | SF-009 |
| S04 | First-Time Setup (profile, courses, weekly availability, preferences; skip). Its steps are its own; it does not open S08 or S15 | after register, or at the next start if not finished | Onboarding — M1 | SF-010 |
| S05 | Home dashboard | tab | Dashboard — M1 | SF-033 |
| S06 | Courses | tab | Courses — M2 | SF-011 |
| S07 | Course Details | S06, S09 | Courses — M4 | SF-031 |
| S08 | Add/Edit Course | S06, S07, S05 setup | Courses — M2 | SF-011 |
| S09 | Archived Courses | S06 | Courses — M2 | SF-011 |
| S10 | Tasks | tab | Tasks — M2 | SF-013 |
| S11 | Task Details | S10, S05, S07, S13 | Tasks — M2 | SF-013 |
| S12 | Add/Edit Task | S05, S07, S10, S11 (edit) | Tasks — M2 | SF-013 |
| S13 | Calendar (daily detail + weekly) | tab | Calendar — M3 | SF-016 |
| S14 | Add/Edit Academic Class | S07, S13 (also through its Timetable list), S05 setup | Calendar — M3 | SF-014 |
| S15 | Study Availability (weekly + overrides) | S13, S16, S25, S05 setup | Calendar — M3 | SF-015 |
| S16 | Study Planner | tab | Planner — M4 | SF-025 |
| S17 | Proposed Plan Review (accept/reject) | S16, S18 (moving a pinned session) | Planner — M4 | SF-025 |
| S18 | Study Session Details (move, unpin, start timer, log) | S16, S13, S05 | Planner — M4 / Tracking — M5 | SF-025, SF-028, SFP-50 |
| S19 | Academic Scanner | S05 quick action, S10 | Scanner — M5 | SF-020 |
| S20 | Extracted Task Review (saves the task itself; it does not open S12) | S19 | Scanner — M5 | SF-021 |
| S21 | Focus Timer | S18 | Tracking — M5 | SF-022, SF-028 |
| S22 | Manual Study Log | S18, S11 | Tracking — M5 | SF-022, SF-028 |
| S23 | Statistics | S05 | Statistics — M2 | SF-032 |
| S24 | Profile | S05, S10, S13, S16 (avatar) | Profile — M1 | SF-010 |
| S25 | Settings (theme, session/break, daily limit) | S24 | Settings — M1 | SF-023 |
| S26 | Notification Preferences | S25 | Notifications — M3 | SF-029, SF-030 |
| S27 | Drafts (list and form; stored only on this phone, D-058) | S10 | Tasks — M2 | SFP-62 |

Two more screens belong to these views and have no number: the weekly Timetable list
(from S13) and the form for one date change (from S15). One way into every
view is checked in the running app by `test/app/route_reachability_test.dart` and
`integration_test/app_smoke_emulator_test.dart` (SFP-38).

## Design tokens
| Token | Value | Use |
|---|---|---|
| primary | `#635BDB` | brand, primary actions, selected tab (seed of `ColorScheme.fromSeed`) |
| success | `#14B8A6` | completed, positive progress |
| warning | `#F59E0B` | due soon, capacity warnings |
| urgent | `#EF4444` | overdue, infeasible deadlines (fills and dots); error colour in the dark theme |
| error (light) | `#B91C1C` | error text, borders, icons and destructive buttons in the light theme (D-047) |
| textPrimary | `#1E293B` | main text (light) |
| textSecondary | `#64748B` | secondary text (light) |
| backgroundLight | `#F8F9FC` | scaffold background (light) |
| font | Inter | all text (bundle via assets or `google_fonts` if approved). **Temporarily the platform default font** until D-P05 is decided (D-010; switch point `AppTheme.fontFamily`) |

Dark theme: derive from the same seed with `Brightness.dark`; semantic colours (success/warning/urgent) exposed via a `ThemeExtension` so widgets never hard-code hex values (SF-007). Implemented in `lib/core/theme/` (`AppTheme`, `StudyFlowColors`, `StudyFlowSpacing`, `StudyFlowRadius`); usage rules in `lib/core/widgets/README.md`. Course colour is user-chosen and stored as a hex string.

## Component and state rules
- Consistent sizes for cards, chips, list tiles, FABs and form fields across modules; reuse `lib/core/widgets/` instead of re-styling per screen.
- Every data screen implements **loading, empty, error** and (where relevant) **permission-denied** states. Empty states for new accounts are the normal case — accounts start empty.
- Forms validate inline (required fields, positive durations, end > start, deadline date **and** time).
- Destructive actions use archive (courses) or soft delete (tasks) with confirmation.
- Accessible contrast in both themes; tap targets ≥ 48 dp; text scales without clipping.

## Mock vs real
| Prototype (mock) | Flutter app (real) |
|---|---|
| Fixed simulated "today" and demo data | Real device clock and student IANA time zone; empty new accounts |
| Fake OCR result | On-device ML Kit + Dart parser |
| Scripted planner output | Pure Dart engine (`docs/SCHEDULING_ENGINE.md`) |
| In-memory state | Firestore via repositories, Riverpod state |
| Instant notifications demo | Android local notifications with permissions; approximate timing |

Demo data in the app must be clearly labelled and only used in explicit demo/testing flows.

### SFP-50 — S18 manual unpin

Show the current pin status from the account-scoped session stream. Unpin is available only for a pinned, planned session whose start is strictly in the future. Explain that the current time slot remains unchanged and future replanning may move it. While saving, disable duplicate actions and prevent Back; show the reason for rejection or failure and retain the current persisted state. The action disappears at the start boundary or when the live session becomes ineligible. D-044 account isolation applies.
