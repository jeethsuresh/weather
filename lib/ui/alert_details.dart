import 'package:flutter/material.dart';
import '../models.dart';
import 'open_link.dart';
import 'weather_style.dart';

// ExpansionTile must not read the containing forecast list's scroll offset.
Key alertTileKey(WeatherAlert alert) =>
    PageStorageKey((alert.sourceUrl, alert.title, alert.expires));

/// Both layouts keep the official wording, including line breaks and advice.
class AlertDetails extends StatelessWidget {
  const AlertDetails({super.key, required this.alert});

  final WeatherAlert alert;

  @override
  Widget build(BuildContext context) {
    final url = alert.sourceUrl;
    final lines = alert.detail.split('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (alert.detail.isEmpty)
          const Text('Alert details are unavailable right now.')
        else
          SelectableText.rich(
            TextSpan(
              children: [
                for (final (index, line) in lines.indexed)
                  TextSpan(
                    text: index == 0 ? line : '\n$line',
                    style:
                        line.trimRight().endsWith(':') && line.length <= 40
                            ? const TextStyle(fontWeight: FontWeight.w700)
                            : null,
                  ),
              ],
            ),
            // SelectableText owns a scroll position distinct from the tile.
            key: const PageStorageKey('alert-text'),
            style: const TextStyle(color: ink, fontSize: 14, height: 1.45),
          ),
        if (url != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('View official alert'),
              style: TextButton.styleFrom(foregroundColor: ink),
              onPressed: () => openLink(context, url.toString()),
            ),
          ),
      ],
    );
  }
}
