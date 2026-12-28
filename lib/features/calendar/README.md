# feature: calendar

Recurring timetable, daily/weekly calendar, availability and overrides (FR-05; S13-S15).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Availability (SF-015, SFP-19)
| File | Role |
|---|---|
| `data/firebase_availability_repository.dart` | `AvailabilityRepository` on Firestore: `availability/weekly`, `availabilityOverrides/{YYYY-MM-DD}`. Every write bumps `plannerState/current.inputRevision` atomically (batch for saves, transaction for delete; deleting a missing override is a no-op). Stamps `updatedAt` from the injected `Clock` |
| `providers/availability_providers.dart` | `availabilityRepositoryProvider` (watches `currentUidProvider`), `weeklyAvailabilityProvider`, `upcomingOverridesProvider` (today … +90 days), one account's streams `weeklyAvailabilityOf` and `availabilityOverridesOf` (invalidate to retry, SFP-48), `availabilityControllerProvider` (writes for the UI), `calendarClockProvider`, `calendarTodayProvider` (today on the student's clock, never the phone's zone; moves on at their midnight and is read again by S13 on resume, SFP-42) |
| `presentation/screens/study_availability_screen.dart` | S15: Weekly tab (multi-slot editor per weekday, saved with one tap) and Date changes tab (upcoming overrides) |
| `presentation/screens/availability_override_screen.dart` | Add/edit one date: Usual (+ busy times), Different times, or Not available (`[]`) |
| `presentation/widgets/time_range_editor.dart` | Chip list + start/end dialog; overlapping ranges are merged and the student is told; end 00:00 = midnight |

Open S15 with `Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StudyAvailabilityScreen()))` (from Calendar S13, Planner S16, Settings S25 and the set-up card on Home S05; first-time setup S04 has its own step). The planner reads the same data through `plannerAvailabilityInputProvider` (`lib/features/planner/presentation/planner_availability_input.dart`).

## Timetable (SF-014, SFP-18)
| File | Role |
|---|---|
| `data/firebase_class_repository.dart` | `ClassRepository` on Firestore: `classes/{classId}`. Add/update in a batch with the `plannerState/current.inputRevision` bump; delete in a transaction (missing class = no-op). Stamps `createdAt`/`updatedAt` from the injected `Clock`; `update` never rewrites `createdAt` |
| `domain/timetable.dart` | Pure rules: `classesOverlap`, `findClassConflict` (same weekday, `[start, end)` overlap, back-to-back allowed, archived courses ignored), `classesOn(LocalDate)` (recurring by local ISO weekday), `ClassFormRules` (end after start, ≥ 30 min, location ≤ 100), labels |
| `providers/timetable_providers.dart` | `classRepositoryProvider` (watches `currentUidProvider`), `timetableClassesProvider` (one account's stream is `timetableClassesOf`; invalidate to retry, SFP-48), `visibleClassesProvider` (archived courses hidden), `timetableControllerProvider` (re-checks conflicts before every save) |
| `presentation/screens/class_form_screen.dart` | S14 Add/Edit academic class: course chips, Lecture/Tutorial/Lab, weekday, time, optional location, live conflict banner, delete with confirmation, discard prompt |
| `presentation/screens/timetable_screen.dart` | Weekly class list (by weekday), opened from the S13 app bar ("Timetable", D-P16 f) |

Weekly only (D-P15): the prototype's one-off classes are not built. The planner reads classes through `plannerClassSlotsProvider` (`lib/features/planner/presentation/planner_class_input.dart`). Courses come from SF-011's `coursesProvider` and new class IDs from `courseIdGeneratorProvider` (`lib/features/courses/providers/course_providers.dart`).

## Calendar (SF-016, SFP-20)
| File | Role |
|---|---|
| `domain/calendar_events.dart` | Pure: `buildCalendarDays` (classes by local weekday; deadlines and sessions placed in the profile zone; archived courses, deleted tasks and cancelled sessions hidden; date-change busy periods), `CalendarEvent` / `CalendarDay`, `weekStartOf` (Saturday, D-060), `todayIn`, `formatClock`, `compareCalendarEvents` |
| `providers/calendar_providers.dart` | `calendarViewProvider` (Day/Week + selected date; watches `currentUidProvider`), `calendarTimeZoneProvider` (profile IANA zone), `calendarSessionsProvider` (accepted sessions facade backed by `studySessionsOf`, keyed by repository and UTC window; D-044), `calendarOverridesProvider` (week's date changes), `calendarWeekProvider` (the 7 `CalendarDay`s, reactive to every source) |
| `presentation/screens/calendar_screen.dart` | S13 Calendar: Day/Week switch, previous/next week, Today, day strip, date-change banner, day list, empty/loading/error states. Tapping opens S14 (class), S11 (deadline), the date change (busy), or S18 (study session, SF-025). App bar: Timetable, Study availability, Add class, profile |
| `presentation/widgets/calendar_event_views.dart` | Row tile, marks, legend and labels (`calendarEventTitle`, `calendarEventKindLabel`, date labels) |
| `presentation/widgets/calendar_week_grid.dart` | Week grid (08:00–22:00, widened for earlier/later entries); a column opens that day |

SF-024 connects accepted sessions through the shared planner facade. Retry invalidates `studySessionsOf` as well as the existing account-keyed calendar families. `calendarWeekProvider` combines the account data through `combineAccountData`.

Missed sessions and overdue tasks (SF-030): `calendarWeekProvider` reads the clock again when the next session ends or the next deadline passes, and S13 when the app is resumed. The accepted plan and logged sessions arrive through the streams.

S24 refuses an unknown time zone (D-057). If one is already stored, S13 shows a message and S15 uses the default zone for "today" (SFP-42).

## Jira tasks touching this folder (key — owner — title)

- SFP-8 (SF-004) — M3 Abdelrahman Selim — Define calendar, availability and settings contracts
- SFP-18 (SF-014) — M3 Abdelrahman Selim — Implement recurring timetable repository and class forms
- SFP-19 (SF-015) — M3 Abdelrahman Selim — Implement weekly availability and dated overrides
- SFP-20 (SF-016) — M3 Abdelrahman Selim — Implement daily detail and weekly academic calendar
- SFP-34 (SF-030) — M3 Abdelrahman Selim — Integrate missed-session and overdue notifications
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
