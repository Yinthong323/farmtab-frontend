// Build-time switches, set with --dart-define. They are off by default.
//
//   flutter run -d windows --dart-define=ENABLE_MASK_EDITOR=true
//
// ENABLE_MASK_EDITOR: show the "Modify Green Mask" developer tool to
// organisation admins. The server must also have ENABLE_MASK_EDITOR=true
// (otherwise its mask-editor endpoints answer 404).
const bool kEnableMaskEditor = bool.fromEnvironment('ENABLE_MASK_EDITOR');
