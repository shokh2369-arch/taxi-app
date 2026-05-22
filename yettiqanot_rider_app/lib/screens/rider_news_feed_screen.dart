import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/api_config.dart';
import '../l10n/app_localizations.dart';
import '../services/rider_api_service.dart';

String _intlLocaleTagForNews(Locale locale) {
  if (locale.languageCode == 'ru') return 'ru';
  if (locale.languageCode == 'uz') {
    if (locale.countryCode == 'Cyrl') return 'uz_Cyrl';
    return 'uz';
  }
  return 'en';
}

/// Server-driven news from `GET /v1/rider/notifications`.
class RiderNewsFeedScreen extends StatefulWidget {
  const RiderNewsFeedScreen({super.key, required this.riderApi});

  final RiderApiService riderApi;

  @override
  State<RiderNewsFeedScreen> createState() => _RiderNewsFeedScreenState();
}

class _RiderNewsFeedScreenState extends State<RiderNewsFeedScreen> {
  List<RiderNotificationItem> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (!ApiConfig.isConfigured) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).t('apiNotConfigured');
        _items = const [];
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.riderApi.fetchRiderNotifications();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = null;
        _items = list;
      });
    } on RiderApiException catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      final friendly = e.code == 'api_not_configured'
          ? l10n.t('apiNotConfigured')
          : e.statusCode == 404
              ? l10n.t('yangiliklarUnavailable')
              : l10n.t('yangiliklarError');
      setState(() {
        _loading = false;
        _error = (e.statusCode == 404 || e.code == 'api_not_configured')
            ? friendly
            : (e.message.isNotEmpty ? e.message : friendly);
        _items = const [];
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).t('yangiliklarError');
        _items = const [];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final localeTag = _intlLocaleTagForNews(Localizations.localeOf(context));

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.t('yangiliklar'),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.t('yangiliklarSubtitle'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.hintColor,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.cloud_off_outlined,
                                    size: 48,
                                    color: theme.hintColor,
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    _error!,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                  const SizedBox(height: 20),
                                  FilledButton(
                                    onPressed: _refresh,
                                    child: Text(l10n.t('retry')),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _refresh,
                            child: _items.isEmpty
                                ? ListView(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    children: [
                                      SizedBox(
                                        height:
                                            MediaQuery.sizeOf(context).height *
                                                0.35,
                                      ),
                                      Icon(
                                        Icons.article_outlined,
                                        size: 52,
                                        color: theme.hintColor,
                                      ),
                                      const SizedBox(height: 16),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 24,
                                        ),
                                        child: Text(
                                          l10n.t('yangiliklarEmpty'),
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.bodyLarge,
                                        ),
                                      ),
                                    ],
                                  )
                                : ListView.separated(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    itemCount: _items.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 10),
                                    itemBuilder: (context, index) {
                                      final n = _items[index];
                                      final title = n.title;
                                      final when = n.createdAt;
                                      String? whenLabel;
                                      if (when != null) {
                                        whenLabel = DateFormat.yMMMd(localeTag)
                                            .add_Hm()
                                            .format(when);
                                      }
                                      return Material(
                                        color: theme.colorScheme.surface,
                                        elevation: 0,
                                        shadowColor: Colors.transparent,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(18),
                                        ),
                                        child: Container(
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(18),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black
                                                    .withValues(alpha: 0.06),
                                                blurRadius: 20,
                                                offset: const Offset(0, 10),
                                              ),
                                            ],
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                if (title != null &&
                                                    title.isNotEmpty) ...[
                                                  Text(
                                                    title,
                                                    style: theme
                                                        .textTheme.titleMedium
                                                        ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 8),
                                                ],
                                                Text(
                                                  n.body,
                                                  style: theme
                                                      .textTheme.bodyMedium,
                                                ),
                                                if (whenLabel != null) ...[
                                                  const SizedBox(height: 10),
                                                  Text(
                                                    whenLabel,
                                                    style: theme
                                                        .textTheme.bodySmall
                                                        ?.copyWith(
                                                      color: theme.hintColor,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
