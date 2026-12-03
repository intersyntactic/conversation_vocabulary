/// The one place this package builds a [FormatException].
library;

/// Refuses [field] as [what]. Every decode refusal goes through here, and
/// it is never given the refused value: a key or value can be any text a
/// sender chose, a token included, and an exception's message reaches logs
/// with wider readers than the logbook. [field] and [what] are built only
/// from this package's own names and list positions.
Never refused(String field, String what) =>
    throw FormatException('$field: $what');
