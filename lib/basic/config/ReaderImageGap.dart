import 'package:flutter/material.dart';
import 'package:pikapika/basic/Method.dart';
import 'package:pikapika/i18.dart';

enum ReaderImageGapMode { percent, size }

const _modeProperty = "readerImageGapMode";
const _valueProperty = "readerImageGap";

ReaderImageGapMode _mode = ReaderImageGapMode.percent;
double _value = 0;

/// Bumped when the image-gap setting is saved, so an open reader can relayout.
final ValueNotifier<int> readerImageGapListenable = ValueNotifier<int>(0);

ReaderImageGapMode get readerImageGapMode => _mode;
double get readerImageGap => _value;

double get readerImageGapMax =>
    _mode == ReaderImageGapMode.percent ? 20.0 : 160.0;

Future<void> initReaderImageGap() async {
  final mode = await method.loadProperty(_modeProperty, "percent");
  _mode = mode == "size" ? ReaderImageGapMode.size : ReaderImageGapMode.percent;
  _value = _stored(double.tryParse(await method.loadProperty(_valueProperty, "0")) ?? 0);
}

double _stored(double value) {
  if (!(value > 0)) return 0;
  final maxValue = readerImageGapMax;
  return value > maxValue ? maxValue : value;
}

Future<void> setReaderImageGapMode(ReaderImageGapMode value) async {
  _mode = value;
  _value = _stored(_value);
  readerImageGapListenable.value++;
  await method.saveProperty(_modeProperty, _mode == ReaderImageGapMode.size ? "size" : "percent");
  await method.saveProperty(_valueProperty, _value.toStringAsFixed(0));
}

Future<void> setReaderImageGap(double value) async {
  _value = _stored(value);
  readerImageGapListenable.value++;
  await method.saveProperty(_valueProperty, _value.toStringAsFixed(0));
}

String readerImageGapModeName() {
  return _mode == ReaderImageGapMode.size ? tr("settings.reader_side_inset.size") : tr("settings.reader_side_inset.percent");
}

String readerImageGapValueLabel(double value) {
  final n = value.toStringAsFixed(0);
  return _mode == ReaderImageGapMode.percent ? "$n%" : n;
}

/// Gap between neighbouring WebToon images along the scroll axis.
double readerImageGapOf(
  BoxConstraints constraints, {
  required bool verticalReader,
}) {
  if (_value <= 0) return 0;
  if (_mode == ReaderImageGapMode.size) return _value;
  final extent = verticalReader ? constraints.maxHeight : constraints.maxWidth;
  if (!extent.isFinite || extent <= 0) return 0;
  return extent * _value / 100.0;
}

/// Separator after item [index]. Only gaps between two comic images are filled.
Widget readerImageGapSeparator({
  required int index,
  required int imageCount,
  required double gap,
  required bool verticalReader,
}) {
  final extent = index < imageCount - 1 ? gap : 0.0;
  return verticalReader ? SizedBox(height: extent) : SizedBox(width: extent);
}

Future<void> chooseReaderImageGapMode(BuildContext context) async {
  final choose = await showDialog<ReaderImageGapMode>(
    context: context,
    builder: (BuildContext context) {
      return SimpleDialog(
        title: Text(tr("settings.reader_image_gap.mode_choose")),
        children: [
          SimpleDialogOption(
            child: Text(tr("settings.reader_side_inset.percent")),
            onPressed: () =>
                Navigator.of(context).pop(ReaderImageGapMode.percent),
          ),
          SimpleDialogOption(
            child: Text(tr("settings.reader_side_inset.size")),
            onPressed: () => Navigator.of(context).pop(ReaderImageGapMode.size),
          ),
        ],
      );
    },
  );
  if (choose != null) {
    await setReaderImageGapMode(choose);
  }
}

class ReaderImageGapSettings extends StatefulWidget {
  const ReaderImageGapSettings({Key? key}) : super(key: key);

  @override
  State<ReaderImageGapSettings> createState() => _ReaderImageGapSettingsState();
}

class _ReaderImageGapSettingsState extends State<ReaderImageGapSettings> {
  @override
  void initState() {
    super.initState();
    readerImageGapListenable.addListener(_onChanged);
  }

  @override
  void dispose() {
    readerImageGapListenable.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final maxValue = readerImageGapMax;
    final shown = _value.clamp(0.0, maxValue).toDouble();
    return Column(
      children: [
        ListTile(
          title: Text(tr("settings.reader_image_gap.mode_title")),
          subtitle: Text(readerImageGapModeName()),
          onTap: () => chooseReaderImageGapMode(context),
        ),
        ListTile(
          title: Text("${tr("settings.reader_image_gap.value")} : ${readerImageGapValueLabel(shown)}"),
          subtitle: Slider(
            min: 0,
            max: maxValue,
            divisions: maxValue.toInt(),
            value: shown,
            label: readerImageGapValueLabel(shown),
            onChanged: (double next) => setReaderImageGap(next.roundToDouble()),
          ),
        ),
      ],
    );
  }
}
