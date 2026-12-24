import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../controller.dart';
import 'interaction_juice.dart';
import 'weather_style.dart';

/// The city is the title and the entry point for switching locations on both displays.
class ForecastHeader extends StatelessWidget {
  const ForecastHeader({
    super.key,
    required this.controller,
    required this.now,
    required this.onPlaces,
    required this.onSettings,
    this.compact = false,
  });

  final WeatherController controller;
  final DateTime now;
  final VoidCallback onPlaces, onSettings;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final place = controller.settings.place;
    final source = controller.forecast?.source.label;
    final foreground = compact ? Colors.white : ink;
    final secondary = compact ? const Color(0xffd5e9fa) : muted;
    final date = DateFormat('EEE, MMM d').format(place.local(now));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                hint: 'Choose a city',
                child: InkWell(
                  onTap: onPlaces,
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            if (place.isCurrentLocation) ...[
                              Icon(
                                Icons.my_location,
                                size: 18,
                                color: foreground,
                              ),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Text(
                                place.name,
                                maxLines: compact ? 1 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: foreground,
                                  height: 1.15,
                                  fontSize: compact ? 19 : 29,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: compact ? -.3 : -.8,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.expand_more,
                              size: 21,
                              color: foreground,
                            ),
                          ],
                        ),
                        if (compact && source != null)
                          Text(
                            source,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: secondary, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            WeatherActionButton(
              tooltip: 'Refresh forecast',
              onPressed:
                  controller.loading
                      ? null
                      : () => controller.refresh(force: true),
              color: foreground,
              icon:
                  controller.loading
                      ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: foreground,
                          semanticsLabel: 'Refreshing forecast',
                        ),
                      )
                      : const Icon(Icons.refresh),
            ),
            WeatherActionButton(
              tooltip: 'Weather settings',
              onPressed: onSettings,
              color: foreground,
              icon: const Icon(Icons.tune),
            ),
          ],
        ),
        if (!compact)
          DefaultTextStyle.merge(
            style: const TextStyle(color: muted, fontSize: 13, height: 1.35),
            child: Wrap(
              spacing: 12,
              children: [
                Text(
                  [
                    if (place.subtitle.isNotEmpty) place.subtitle,
                    date,
                  ].join(' · '),
                ),
                if (source != null) Text(source),
              ],
            ),
          ),
      ],
    );
  }
}
