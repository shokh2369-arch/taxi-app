import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';

import '../l10n/app_localizations.dart';
import '../services/rider_api_service.dart';
import '../widgets/press_scale.dart';

bool privacyPolicyContentLooksLikeHtml(String s) {
  final t = s.trim();
  if (t.isEmpty) return false;
  final lower = t.toLowerCase();
  if (lower.startsWith('<!doctype') || lower.startsWith('<html')) {
    return true;
  }
  return RegExp(
    r'<(p|div|br|h[1-6]|ul|ol|li|a|table|tr|td|th|img|strong|em|span|section|article)\b',
    caseSensitive: false,
  ).hasMatch(t);
}

/// Loads a legal document from `GET /v1/rider/legal/active` (Bearer).
class PrivacyPolicyScreen extends StatefulWidget {
  const PrivacyPolicyScreen({
    super.key,
    required this.riderApi,
    required this.onAuthLost,
    required this.appBarTitle,
    this.documentTypeCandidates = const [
      'privacy_policy_user',
      'privacy_policy',
    ],
  });

  /// Stable route name for navigation observability / tests.
  static const String routeName = '/rider/legal/document';

  static MaterialPageRoute<void> materialRoute({
    required RiderApiService riderApi,
    required Future<void> Function() onAuthLost,
    required String appBarTitle,
    List<String> documentTypeCandidates = const [
      'privacy_policy_user',
      'privacy_policy',
    ],
  }) {
    return MaterialPageRoute<void>(
      settings: RouteSettings(
        name: routeName,
        arguments: {'title': appBarTitle, 'types': documentTypeCandidates},
      ),
      builder: (_) => PrivacyPolicyScreen(
        riderApi: riderApi,
        onAuthLost: onAuthLost,
        appBarTitle: appBarTitle,
        documentTypeCandidates: documentTypeCandidates,
      ),
    );
  }

  final RiderApiService riderApi;
  final Future<void> Function() onAuthLost;
  final String appBarTitle;
  final List<String> documentTypeCandidates;

  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
  String? _content;
  String? _errorMessage;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final text = await widget.riderApi.fetchLegalDocumentContent(
        widget.documentTypeCandidates,
      );
      if (!mounted) return;
      setState(() {
        _content = text;
        _loading = false;
      });
    } on RiderApiException catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      if (e.statusCode == 401) {
        await widget.onAuthLost();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.t('sessionExpiredSignInAgain'))),
        );
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _loading = false;
        _errorMessage = _mapErrorToMessage(e, l10n);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = e.toString();
      });
    }
  }

  String _mapErrorToMessage(RiderApiException e, AppLocalizations l10n) {
    if (e.code == 'privacy_policy_missing' || e.code == 'legal_document_missing') {
      return l10n.t('legalDocumentMissing');
    }
    final sc = e.statusCode;
    if (sc != null && sc >= 500 && sc <= 599) {
      return l10n.t('privacyPolicyServerError');
    }
    switch (e.code) {
      case 'timeout':
        return l10n.t('loginErrTimeout');
      case 'network':
        return l10n.t('loginErrNetwork');
      case 'api_not_configured':
        return l10n.t('apiNotConfigured');
      default:
        return e.message;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.appBarTitle),
      ),
      body: SafeArea(
        child: _buildBody(theme, l10n),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, AppLocalizations l10n) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
              PressScale(
                child: FilledButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.t('retry')),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final raw = _content ?? '';
    final asHtml = privacyPolicyContentLooksLikeHtml(raw);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: asHtml
          ? Html(
              data: raw,
              shrinkWrap: true,
              style: {
                'body': Style(
                  margin: Margins.zero,
                  color: theme.colorScheme.onSurface,
                  fontSize: FontSize(
                    theme.textTheme.bodyLarge?.fontSize ?? 16,
                  ),
                ),
                'a': Style(
                  color: theme.colorScheme.primary,
                ),
                'h1': Style(
                  fontSize: FontSize(
                    theme.textTheme.headlineSmall?.fontSize ?? 22,
                  ),
                  fontWeight: FontWeight.w700,
                ),
                'h2': Style(
                  fontSize: FontSize(
                    theme.textTheme.titleLarge?.fontSize ?? 20,
                  ),
                  fontWeight: FontWeight.w600,
                ),
              },
            )
          : SelectableText(
              raw,
              style: theme.textTheme.bodyLarge,
            ),
    );
  }
}
