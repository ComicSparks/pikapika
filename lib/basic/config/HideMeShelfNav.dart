import 'package:pikapika/i18.dart';
import 'package:event/event.dart';
import 'package:flutter/material.dart';
import '../Method.dart';

const _propertyName = "hideMeShelfNav";

late bool _hideMeShelfNav;

bool get hideMeShelfNav => _hideMeShelfNav;

var hideMeShelfNavEvent = Event<EventArgs>();

Future initHideMeShelfNav() async {
  _hideMeShelfNav =
      (await method.loadProperty(_propertyName, "false")) == "true";
}

Widget hideMeShelfNavSetting() {
  return StatefulBuilder(
    builder: (BuildContext context, void Function(void Function()) setState) {
      return SwitchListTile(
        title: Text(tr("settings.hide_me_shelf_nav.title")),
        value: _hideMeShelfNav,
        onChanged: (value) async {
          await method.saveProperty(_propertyName, "$value");
          _hideMeShelfNav = value;
          setState(() {});
          hideMeShelfNavEvent.broadcast();
        },
      );
    },
  );
}
