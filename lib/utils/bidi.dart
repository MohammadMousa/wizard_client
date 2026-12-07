/// Wraps text the user typed (an address, its label, a phone) in a
/// first-strong isolate: it takes its own direction from its first letter and
/// keeps its numbers in place, whatever the language around it.
String isolate(String text) => text.isEmpty ? text : '\u2068$text\u2069';
