import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../../organizer/presentation/organizer_labels.dart';

/// Local attribution only; these fixed URLs are never fetched or opened
/// automatically. Copy requires an explicit user interaction.
class CreditsScreen extends StatefulWidget {
  const CreditsScreen({super.key});

  static const creatorUrl = 'https://www.streamlinehq.com';
  static const licenseUrl = 'https://creativecommons.org/licenses/by/4.0/';

  @override
  State<CreditsScreen> createState() => _CreditsScreenState();
}

class _CreditsScreenState extends State<CreditsScreen> {
  bool? _copied;

  Future<void> _copy(String address) async {
    bool copied;
    try {
      await Clipboard.setData(ClipboardData(text: address));
      copied = true;
    } on PlatformException {
      copied = false;
    } on MissingPluginException {
      copied = false;
    }
    if (!mounted) return;
    setState(() => _copied = copied);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassFeaturePage(
      title: orgText(context, 'Credits and licenses', 'Авторы и лицензии'),
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Streamline Core Line',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                orgText(
                  context,
                  '39 verified Core Line icons by Streamline, licensed under CC BY 4.0.',
                  '39 проверенных иконок Core Line от Streamline под лицензией CC BY 4.0.',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                orgText(
                  context,
                  'The supplied SVGs were renamed for app integration and are scaled and recolored at render time.',
                  'Полученные SVG переименованы для приложения, а цвет и масштаб меняются при отображении.',
                ),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              Text(
                orgText(context, 'Creator', 'Автор'),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              const SelectableText(CreditsScreen.creatorUrl),
              const SizedBox(height: 4),
              FamiliarTextButton(
                key: const Key('creditsCopyCreator'),
                onPressed: () => _copy(CreditsScreen.creatorUrl),
                child: Text(
                  orgText(
                    context,
                    'Copy creator link',
                    'Копировать ссылку автора',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                orgText(context, 'License', 'Лицензия'),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              const SelectableText(CreditsScreen.licenseUrl),
              const SizedBox(height: 4),
              FamiliarTextButton(
                key: const Key('creditsCopyLicense'),
                onPressed: () => _copy(CreditsScreen.licenseUrl),
                child: Text(
                  orgText(
                    context,
                    'Copy license link',
                    'Копировать ссылку лицензии',
                  ),
                ),
              ),
              if (_copied != null) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _copied!
                        ? orgText(context, 'Link copied', 'Ссылка скопирована')
                        : orgText(
                            context,
                            'Could not copy. Select the address manually.',
                            'Не удалось скопировать. Выделите адрес вручную.',
                          ),
                    key: const Key('creditsCopyFeedback'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        GlassPanel(
          child: Text(
            orgText(
              context,
              'This credit covers the 39 verified icons only. Redistribution rights for the remaining 12 artwork selections are not yet verified.',
              'Эта атрибуция относится только к 39 проверенным иконкам. Право на распространение остальных 12 изображений пока не подтверждено.',
            ),
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
