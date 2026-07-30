/// Everything needed to read and edit Icarus saves.
///
/// Split into three layers:
///  * `format/` — the binary and container formats a prospect save uses.
///  * `tables/` — typed views over data extracted from the game's own tables.
///  * `generated/` — those tables, compiled to `const` Dart maps.
library;

export 'format/blob_codec.dart';
export 'format/prospect_actors.dart';
export 'format/prospect_document.dart';
export 'format/ue_reader.dart';
export 'format/ue_splice.dart';
export 'format/ue_writer.dart';

export 'tables/alteration_row.dart';
export 'tables/item_row.dart';
export 'tables/item_stat.dart';
export 'tables/modifier_row.dart';
export 'tables/stat_row.dart';

export 'generated/generated.dart';
