import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_colors.dart';
import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../data/scan_image_source.dart';
import '../../domain/scan_problem.dart';
import '../../providers/scanner_providers.dart';

/// S19 — choose or take a photo of an English announcement and read its text
/// on the phone (SF-020).
class AcademicScannerScreen extends ConsumerWidget {
  const AcademicScannerScreen({super.key, this.onTextRecognized});

  /// Handoff to S20 (SF-021): called once per successful scan with the
  /// recognized text, line breaks included. The image is already deleted and
  /// the scanner is reset, so coming back starts a new scan. Without a
  /// callback the text is shown here.
  final ValueChanged<String>? onTextRecognized;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scanner = ref.watch(scannerControllerProvider);
    final controller = ref.read(scannerControllerProvider.notifier);
    final handOff = onTextRecognized;
    if (handOff != null) {
      ref.listen(scannerControllerProvider, (previous, next) {
        final text = next.recognizedText;
        if (text == null || previous?.recognizedText != null) return;
        controller.startOver();
        handOff(text);
      });
    }

    final textTheme = Theme.of(context).textTheme;
    final text = scanner.recognizedText;
    final problem = scanner.problem;
    final canRetry =
        problem == ScanProblem.noText ||
        problem == ScanProblem.recognitionFailed;

    return Scaffold(
      appBar: AppBar(title: const Text('Academic Scanner')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Scan an English course announcement, one academic task at a '
                'time.',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: StudyFlowSpacing.sectionGap),
              if (text != null)
                _RecognizedText(text)
              else
                _ImageArea(state: scanner, onCancelScan: controller.cancelScan),
              if (problem != null) ...[
                const SizedBox(height: StudyFlowSpacing.md),
                _ProblemBanner(problem),
              ],
              const SizedBox(height: StudyFlowSpacing.sectionGap),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      key: const Key('scannerCameraButton'),
                      onPressed: scanner.isBusy
                          ? null
                          : () => controller.pick(ScanImageOrigin.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Take photo'),
                    ),
                  ),
                  const SizedBox(width: StudyFlowSpacing.sm),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      key: const Key('scannerGalleryButton'),
                      onPressed: scanner.isBusy
                          ? null
                          : () => controller.pick(ScanImageOrigin.gallery),
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Gallery'),
                    ),
                  ),
                ],
              ),
              if (text == null) ...[
                const SizedBox(height: StudyFlowSpacing.md),
                FilledButton.icon(
                  key: const Key('scannerScanButton'),
                  onPressed: scanner.canScan ? controller.scan : null,
                  icon: Icon(
                    canRetry ? Icons.refresh : Icons.document_scanner_outlined,
                  ),
                  label: Text(canRetry ? 'Try again' : 'Scan announcement'),
                ),
              ],
              const SizedBox(height: StudyFlowSpacing.md),
              Text(
                'English only · one task per scan · the image is discarded '
                'after extraction and never saved as an attachment.',
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Empty state or preview, with the progress shown over it while scanning.
class _ImageArea extends StatelessWidget {
  const _ImageArea({required this.state, required this.onCancelScan});

  static const _minHeight = 320.0;

  final ScannerState state;
  final VoidCallback onCancelScan;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final path = state.imagePath;
    final scanning = state.phase == ScannerPhase.scanning;
    return Container(
      constraints: const BoxConstraints(minHeight: _minHeight),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(StudyFlowRadius.card),
        border: Border.all(color: scheme.outlineVariant, width: 2),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (path == null)
            const EmptyStateView(
              icon: Icons.image_outlined,
              title: 'No image selected',
              message: 'Take a photo or choose one from the gallery.',
            )
          else
            ExcludeSemantics(
              excluding: scanning,
              child: _Preview(key: ValueKey(path), path: path),
            ),
          if (scanning) ...[
            Positioned.fill(
              child: ColoredBox(color: scheme.surface.withValues(alpha: 0.9)),
            ),
            Padding(
              padding: const EdgeInsets.all(StudyFlowSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const LoadingView(label: 'Reading the text on your phone…'),
                  const SizedBox(height: StudyFlowSpacing.sm),
                  TextButton(
                    key: const Key('scannerCancelButton'),
                    onPressed: onCancelScan,
                    child: const Text('Cancel scan'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shows the temporary image, decoded at screen size, and drops the decoded
/// pixels from Flutter's image cache when the image is replaced or closed.
class _Preview extends StatefulWidget {
  const _Preview({super.key, required this.path});

  final String path;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  ImageProvider? _image;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _image ??= ResizeImage(
      FileImage(File(widget.path)),
      width:
          MediaQuery.widthOf(context) *
          MediaQuery.devicePixelRatioOf(context) ~/
          1,
      policy: ResizeImagePolicy.fit,
    );
  }

  @override
  void dispose() {
    _image?.evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Image(
    key: const Key('scannerPreview'),
    image: _image!,
    height: _ImageArea._minHeight,
    width: double.infinity,
    fit: BoxFit.contain,
    semanticLabel: 'Selected announcement image',
    errorBuilder: (_, _, _) => EmptyStateView(
      icon: Icons.broken_image_outlined,
      title: ScanProblem.imageUnopenable.title,
      message: ScanProblem.imageUnopenable.message,
    ),
  );
}

class _ProblemBanner extends StatelessWidget {
  const _ProblemBanner(this.problem);

  final ScanProblem problem;

  @override
  Widget build(BuildContext context) {
    final colors = context.studyFlowColors;
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        key: const Key('scannerProblem'),
        padding: const EdgeInsets.all(StudyFlowSpacing.md),
        decoration: BoxDecoration(
          color: colors.urgentTint,
          borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: colors.onUrgentTint),
            const SizedBox(width: StudyFlowSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    problem.title,
                    style: textTheme.titleMedium?.copyWith(
                      color: colors.onUrgentTint,
                    ),
                  ),
                  const SizedBox(height: StudyFlowSpacing.xs),
                  Text(
                    problem.message,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onUrgentTint,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecognizedText extends StatelessWidget {
  const _RecognizedText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      // Otherwise screen readers get the title and note as the text's hint.
      semanticContainer: false,
      child: Padding(
        padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              container: true,
              liveRegion: true,
              child: Text('Text found', style: textTheme.titleMedium),
            ),
            const SizedBox(height: StudyFlowSpacing.sm),
            SelectableText(
              text,
              key: const Key('scannerRecognizedText'),
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: StudyFlowSpacing.md),
            Text(
              'The image has been discarded and nothing was saved. Turning '
              'this text into a task is not available yet.',
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
