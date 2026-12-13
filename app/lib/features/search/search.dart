/// Public API of the independent Local-First search module.
/// Import this one library in future forms; never copy the search implementation.
library;

export 'search_field.dart' show SearchField;
export 'search_select.dart' show SearchSelect, SearchChoice;
export 'search_screen.dart' show SearchScreen, SearchButton, openSearch;
export 'search_models.dart' show SearchHit, SearchRequest, SearchPage;
export 'search_providers.dart' show localSearchProvider;
export 'search_remote.dart' show SearchRemote;
