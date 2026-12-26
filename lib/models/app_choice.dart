import 'monitored_service.dart';

/// An installed app and the services in it, to choose from.
class AppChoice {
  AppChoice(this.packageName, this.name, this.services);

  final String packageName, name;
  final List<RunningService> services;

  /// By name, each with its own services before those of its libraries.
  static List<AppChoice> group(Iterable<RunningService> all) {
    final apps = <String, List<RunningService>>{};
    for (final s in all) {
      (apps[s.packageName] ??= []).add(s);
    }
    int own(RunningService s) => s.isAppOwned ? 0 : 1;
    return [
      for (final MapEntry(:key, :value) in apps.entries)
        AppChoice(
            key,
            value.first.appName ?? key,
            value
              ..sort((a, b) => own(a) != own(b)
                  ? own(a) - own(b)
                  : a.serviceClass.compareTo(b.serviceClass)))
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// Any of it, including what [suggested] leaves out.
  bool get isRunning => services.any((s) => s.isRunning);

  /// What to watch if someone only says "this app": the parts of it that are
  /// running. Those Android starts itself, such as jobs and accessibility
  /// services, are left out, and so are those nobody else may start if there
  /// is anything better.
  List<RunningService> get suggested {
    final running = [
      for (final s in services)
        if (s.isRunning && !s.permission.startsWith('android.permission.BIND_'))
          s
    ];
    for (final fits in <bool Function(RunningService)>[
      (s) => s.isAppOwned && s.isExported,
      (s) => s.isAppOwned,
      (_) => true,
    ]) {
      final found = running.where(fits).toList();
      if (found.isNotEmpty) return found;
    }
    return const [];
  }

  bool matches(String query) =>
      matchesName(query) || services.any((s) => serviceMatches(s, query));

  /// The app itself, not what is in it.
  bool matchesName(String query) {
    final q = query.toLowerCase();
    return name.toLowerCase().contains(q) ||
        packageName.toLowerCase().contains(q);
  }

  static bool serviceMatches(RunningService s, String query) =>
      s.serviceClass.toLowerCase().contains(query.toLowerCase());
}
