import 'app_localizations.dart';

/// Human-readable trip status for the active trip sheet and status notifications.
String tripStatusDisplayLabel(AppLocalizations l10n, String status) {
  final s = status.trim().toUpperCase();
  if (s == 'PENDING' || s == 'ASSIGNED') {
    return l10n.t('statusSearching');
  }
  if (s == 'WAITING') {
    return l10n.t('statusOnTheWay');
  }
  if (s == 'ARRIVED') {
    return l10n.t('statusArrived');
  }
  if (s == 'STARTED') {
    return l10n.t('statusInProgress');
  }
  if (s == 'FINISHED') {
    return l10n.t('statusFinished');
  }
  if (s.startsWith('CANCEL')) {
    return l10n.t('statusCancelled');
  }
  return s.isEmpty ? l10n.t('statusUnknown') : s;
}
