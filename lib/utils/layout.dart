import 'package:flutter/widgets.dart';

/// The widths of the web design: phones use the mobile design; from
/// [webFrom] the site header and one sheet; the category rail from
/// [railFrom]; the cart beside the shop from [cartColumnFrom].
const double webFrom = 641;
const double railFrom = 900;
const double cartColumnFrom = 1200;

bool isWebLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= webFrom;
