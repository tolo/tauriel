/// Centrally ordered framework route slots.
///
/// A slot handler returns 404 to fall through to the next slot.
enum TaurielRouteSlot { commands, pages, events, frameworkAssets, appAssets }

/// Declares which security profile a mounted handler expects.
///
/// Enforcement is added by the security story; the runtime preserves the
/// declaration while composing the handler into the shared route cascade.
enum MountSecurity { baseline, guest }
