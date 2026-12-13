import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'search_models.dart';
import 'search_registry.dart';

/// Read-only projection: no hidden entity payload, no financial mutation.
Future<void> showSearchDetails(BuildContext context, SearchHit hit) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheet).height * .75,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(hit.title, style: Theme.of(sheet).textTheme.titleLarge),
                  SelectableText('المعرّف: ${hit.id}'),
                  for (final entry in hit.values.entries)
                    ListTile(
                      title: Text(entry.key),
                      subtitle: SelectableText(entry.value),
                    ),
                  if (hit.at != null) Text(hit.at!.toLocal().toString()),
                  FilledButton.icon(
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('فتح الشاشة المختصة'),
                    onPressed: () {
                      Navigator.pop(sheet);
                      context.go(searchSpec(hit.topic).route);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
