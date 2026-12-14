import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/core/widgets/shad_app_bar.dart';
import 'package:ai_alarm/core/widgets/shad_scaffold.dart';
import 'package:ai_alarm/features/donate/data/donate_links.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show LucideIcons, ShadButton, ShadCard, ShadSonner, ShadTheme, ShadToast;
import 'package:url_launcher/url_launcher.dart';

class DonateScreen extends StatelessWidget {
  const DonateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return MaxWidth(
      child: ShadScaffold(
        appBar: ShadAppBar(title: localizations.donateTitle),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ShadCard(
                    title: Text(
                      localizations.donateTitle,
                      style: theme.textTheme.large,
                    ),
                    description: Text(localizations.donateDescription),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          ShadButton(
                            leading: const Icon(LucideIcons.coffee, size: 16),
                            onPressed: () =>
                                _openLink(context, DonateLinks.kofiUrl),
                            child: Text(localizations.donateSupportKofi),
                          ),
                          ShadButton.outline(
                            leading: const Icon(
                              LucideIcons.handCoins,
                              size: 16,
                            ),
                            onPressed: () => _openLink(
                              context,
                              DonateLinks.githubSponsorsUrl,
                            ),
                            child: Text(localizations.donateSupportGithub),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openLink(BuildContext context, String? url) async {
    final uri = url != null ? Uri.tryParse(url) : null;
    final launched =
        uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ShadSonner.of(context).show(
        ShadToast.destructive(title: Text(context.tr.donateOpenLinkFailed)),
      );
    }
  }
}
