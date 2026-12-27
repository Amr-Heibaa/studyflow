# core

Shared infrastructure: `theme/` (SF-007; the chosen theme mode is in `lib/features/settings/`), `constants/`, `utils/` (incl. injectable Clock), `errors/`, `services/` (Firebase init SF-002, `local_notifications.dart` SF-029: the plugin behind an interface; features use `ReminderScheduler`), `widgets/` (SF-007; catalogue and usage in `widgets/README.md`). No feature logic here.
