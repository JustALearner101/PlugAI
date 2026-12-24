import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/features/artifacts/domain/artifact_detector.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

class ArtifactPreviewSheet extends StatefulWidget {
  const ArtifactPreviewSheet({
    super.key,
    required this.artifact,
  });

  final DetectedArtifact artifact;

  static Future<void> show(BuildContext context, DetectedArtifact artifact) {
    return showPlugSheet<void>(
      context: context,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.92,
        child: ArtifactPreviewSheet(artifact: artifact),
      ),
    );
  }

  @override
  State<ArtifactPreviewSheet> createState() => _ArtifactPreviewSheetState();
}

class _ArtifactPreviewSheetState extends State<ArtifactPreviewSheet> {
  WebViewController? _webController;
  bool _showCode = false;
  bool _isLoading = true;
  String? _blockedNavNotice;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_webController == null) {
      _initWebView(context.isDark);
    }
  }

  void _initWebView(bool isDark) {
    final html = ArtifactDetector.buildSandboxedHtml(
      widget.artifact,
      isDark: isDark,
    );

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(isDark ? const Color(0xFF171717) : Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
          },
          onNavigationRequest: (request) {
            final url = request.url;
            if (url == 'about:blank' || url.startsWith('data:')) {
              return NavigationDecision.navigate;
            }
            if (mounted) {
              setState(() {
                _blockedNavNotice =
                    'External navigation blocked inside sandbox ($url)';
              });
            }
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadHtmlString(html);

    _webController = controller;
  }

  void _reload() {
    setState(() {
      _isLoading = true;
      _blockedNavNotice = null;
    });
    _initWebView(context.isDark);
  }

  Future<void> _exportArtifact() async {
    final tempDir = await getTemporaryDirectory();
    final safeName = widget.artifact.title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final fileName =
        '${safeName.isEmpty ? 'artifact' : safeName}.${widget.artifact.fileExtension}';
    final file = File(p.join(tempDir.path, fileName));
    await file.writeAsString(widget.artifact.code);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: widget.artifact.title,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.artifact.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      widget.artifact.kindLabel,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 146,
                child: PlugSegmentedControl<bool>(
                  compact: true,
                  value: _showCode,
                  options: const [
                    PlugSegmentOption(value: false, label: 'Preview'),
                    PlugSegmentOption(value: true, label: 'Code'),
                  ],
                  onChanged: (v) => setState(() => _showCode = v),
                ),
              ),
              const SizedBox(width: 8),
              PlugCircleIconButton(
                icon: Icons.close_rounded,
                size: 34,
                iconSize: 18,
                tooltip: 'Close',
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
        ),

        Divider(height: 1, color: c.borderSubtle),

        if (_blockedNavNotice != null)
          Container(
            width: double.infinity,
            color: c.warning.withValues(alpha: 0.14),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              _blockedNavNotice!,
              style: TextStyle(fontSize: 12, color: c.warning),
            ),
          ),

        Expanded(
          child: _showCode
              ? Container(
                  width: double.infinity,
                  color: c.codeBg,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      widget.artifact.code,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        height: 1.5,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                )
              : Stack(
                  children: [
                    if (_webController != null)
                      WebViewWidget(controller: _webController!),
                    if (_isLoading)
                      const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                  ],
                ),
        ),

        Divider(height: 1, color: c.borderSubtle),

        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              children: [
                PlugButton(
                  label: 'Reload',
                  icon: Icons.refresh_rounded,
                  variant: PlugButtonVariant.ghost,
                  compact: true,
                  onPressed: _reload,
                ),
                const Spacer(),
                PlugButton(
                  label: 'Copy',
                  icon: Icons.copy_rounded,
                  variant: PlugButtonVariant.secondary,
                  compact: true,
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: widget.artifact.code),
                    );
                    PlugToast.show(
                      context,
                      'Artifact code copied',
                      tone: PlugToastTone.success,
                    );
                  },
                ),
                const SizedBox(width: 8),
                PlugButton(
                  label: 'Export',
                  icon: Icons.ios_share_rounded,
                  compact: true,
                  onPressed: _exportArtifact,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
