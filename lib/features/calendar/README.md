# feature: calendar

Recurring timetable, daily/weekly calendar, availability and overrides (FR-05; S13-S15).

Layout (create only what the task needs): `data/` (repositories, Firestore mapping) · `domain/` (pure logic) · `providers/` (Riverpod) · `presentation/screens/` · `presentation/widgets/`.

Rules: see `/AGENTS.md` and `docs/ARCHITECTURE.md`. Widgets never call Firestore.

## Availability (SF-015, SFP-19)
| File | Role |
|---|---|
| `data/firebase_availability_repository.dart` | `AvailabilityRepository` on Firestore: `availability/weekly`, `availabilityOverrides/{YYYY-MM-DD}`. Every write bumps `plannerState/current.inputRevision` atomically (batch for saves, transaction for delete; deleting a missing override is a no-op). Stamps `updatedAt` from the injected `Clock` |
| `providers/availability_providers.dart` | `availabilityRepositoryProvider` (watches `currentUidProvider`), `weeklyAvailabilityProvider`, `upcomingOverridesProvider` (today … +90 days), `availabilityControllerProvider` (writes for the UI), `calendarClockProvider`, `calendarTodayProvider` |
| `presentation/screens/study_availability_screen.dart` | S15: Weekly tab (multi-slot editor per weekday, saved with one tap) and Date changes tab (upcoming overrides) |
| `presentation/screens/availability_override_screen.dart` | Add/edit one date: Usual (+ busy times), Different times, or Not available (`[]`) |
| `presentation/widgets/time_range_editor.dart` | Chip list + start/end dialog; overlapping ranges are merged and the student is told; end 00:00 = midnight |
| `presentation/screens/calendar_tab_screen.dart` | **Temporary** Calendar tab root with entries to the timetable (SF-014) and S15, replaced by SF-016 |

Open S15 with `Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StudyAvailabilityScreen()))` (Planner S16, Settings S25, first-time setup S04). The planner reads the same data through `plannerAvailabilityInputProvider` (`lib/features/planner/presentation/planner_availability_input.dart`).

## Timetable (SF-014, SFP-18)
| File | Role |
|---|---|
| `data/firebase_class_repository.dart` | `ClassRepository` on Firestore: `classes/{classId}`. Add/update in a batch with the `plannerState/current.inputRevision` bump; delete in a transaction (missing class = no-op). Stamps `createdAt`/`updatedAt` from the injected `Clock`; `update` never rewrites `createdAt` |
| `domain/timetable.dart` | Pure rules: `classesOverlap`, `findClassConflict` (same weekday, `[start, end)` overlap, back-to-back allowed, archived courses ignored), `classesOn(LocalDate)` (recurring by local ISO weekday), `ClassFormRules` (end after start, ≥ 30 min, location ≤ 100), labels |
| `providers/timetable_providers.dart` | `classRepositoryProvider` (watches `currentUidProvider`), `timetableClassesProvider`, `visibleClassesProvider` (archived courses hidden), `timetableControllerProvider` (re-checks conflicts before every save) |
| `presentation/screens/class_form_screen.dart` | S14 Add/Edit academic class: course chips, Lecture/Tutorial/Lab, weekday, time, optional location, live conflict banner, delete with confirmation, discard prompt |
| `presentation/screens/timetable_screen.dart` | **Temporary** weekly class list (by weekday) opened from the Calendar tab, replaced by the SF-016 calendar views |

Weekly only (D-P15): the prototype's one-off classes are not built. The planner reads classes through `plannerClassSlotsProvider` (`lib/features/planner/presentation/planner_class_input.dart`). Courses come from SF-011's `coursesProvider` and new class IDs from `courseIdGeneratorProvider` (`lib/features/courses/providers/course_providers.dart`).

## Jira tasks touching this folder (key — owner — title)

- SFP-8 (SF-004) — M3 Abdelrahman Selim — Define calendar, availability and settings contracts
- SFP-18 (SF-014) — M3 Abdelrahman Selim — Implement recurring timetable repository and class forms
- SFP-19 (SF-015) — M3 Abdelrahman Selim — Implement weekly availability and dated overrides
- SFP-20 (SF-016) — M3 Abdelrahman Selim — Implement daily detail and weekly academic calendar
- SFP-34 (SF-030) — M3 Abdelrahman Selim — Integrate missed-session and overdue notifications
- SFP-38 (SF-034) — M1 Amr Heiba — Integrate authentication, onboarding and all module routes

Live keys/status: `docs/planning/JIRA_MAPPING.json` and Jira project SFP.
