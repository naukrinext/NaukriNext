import 'package:flutter/semantics.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

void configurePlatformWebApp() {
  usePathUrlStrategy();
  SemanticsBinding.instance.ensureSemantics();
}
