import 'package:flutter/material.dart';

import 'TextTabs.dart';

// 漫画的说明
class ComicDescriptionCard extends StatelessWidget {
  final String description;

  const ComicDescriptionCard({Key? key, required this.description})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(
        top: 5,
        bottom: 5,
        left: 10,
        right: 10,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: softDividerColor(context),
            width: 0.6,
          ),
        ),
      ),
      child: SelectableText(description, style: _categoriesStyle),
    );
  }
}

const _categoriesStyle = TextStyle(
  fontSize: 13,
  color: Colors.grey,
);
