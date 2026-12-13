import 'package:flutter/material.dart';

Future<void> searchInventoryVariants(
  String query,
  Future<List<Map<String, dynamic>>> Function(String) search,
  StateSetter setDialogState,
  void Function(List<Map<String, dynamic>>) setItems,
  void Function(bool) setSearching,
  void Function(bool) setFailed,
  void Function(String) setFilter,
  int Function() nextGeneration,
  int Function() currentGeneration,
  bool Function() isOpen,
  String errorText,
) async {
  final term = query.trim();
  if (term.length < 2) {
    setDialogState(() {
      setSearching(false);
      setFailed(false);
    });
    return;
  }
  final generation = nextGeneration();
  setDialogState(() {
    setFilter(term);
    setSearching(true);
    setFailed(false);
  });
  try {
    final results = await search(term);
    if (!isOpen() || generation != currentGeneration()) return;
    setDialogState(() {
      setItems(results);
      setSearching(false);
    });
  } catch (_) {
    if (!isOpen() || generation != currentGeneration()) return;
    setDialogState(() {
      setFailed(true);
      setSearching(false);
    });
  }
}
