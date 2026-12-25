/// Watched permissions that are no longer granted. Keys are "package/class".
int revokedCount(Set<String> watched, Set<String> granted,
        {required bool Function(String packageName) installed}) =>
    watched
        .difference(granted)
        .where((k) => installed(k.split('/').first))
        .length;
