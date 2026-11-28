import 'package:flutter/material.dart';

import '../../../app/visuals.dart';
import '../application/image_importer.dart';

/// Choose a familiar photo app without granting access to the entire library.
Future<ImageSource?> chooseImageSource(BuildContext context) =>
    showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NexaSheetHeader(
                  title: 'Add image',
                  subtitle: 'Choose where to browse your photos.',
                  onClose: () => Navigator.pop(context),
                ),
                for (final source in ImageSource.values)
                  ListTile(
                    key: ValueKey('image-source-${source.name}'),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    leading: Icon(switch (source) {
                      ImageSource.gallery => Icons.photo_library_outlined,
                      ImageSource.googlePhotos => Icons.photo_outlined,
                      ImageSource.files => Icons.folder_open_rounded,
                    }),
                    title: Text(switch (source) {
                      ImageSource.gallery => 'Gallery',
                      ImageSource.googlePhotos => 'Google Photos',
                      ImageSource.files => 'Files',
                    }),
                    subtitle: Text(switch (source) {
                      ImageSource.gallery => 'Photos and albums',
                      ImageSource.googlePhotos => 'Open the Google Photos app',
                      ImageSource.files => 'Browse folders',
                    }),
                    trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                    onTap: () => Navigator.pop(context, source),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
