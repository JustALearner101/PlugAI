import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/features/search/data/web_search_service.dart';
import 'package:url_launcher/url_launcher.dart';

/// Sleek horizontal source citation pills (ChatGPT Search / Perplexity / Gemini style).
class CitationsStrip extends StatelessWidget {
  const CitationsStrip({
    super.key,
    required this.citations,
  });

  final List<WebSearchResult> citations;

  @override
  Widget build(BuildContext context) {
    if (citations.isEmpty) return const SizedBox.shrink();
    final c = context.colors;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SizedBox(
        height: 30,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: citations.length,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (ctx, i) {
            final item = citations[i];
            return Material(
              color: c.surface,
              shape: StadiumBorder(
                side: BorderSide(color: c.borderSubtle),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  final uri = Uri.tryParse(item.url);
                  if (uri != null &&
                      (uri.scheme == 'https' || uri.scheme == 'http')) {
                    launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: c.surfaceElevated,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: c.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: Text(
                          item.domain,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.north_east_rounded,
                        size: 12,
                        color: c.textTertiary,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
