# LazComponentTray

LazComponentTray puts timers, menus, datasets and other non-visual components in a tray beside the Lazarus form designer. Selecting a component in the tray also selects it in the Object Inspector.

## Installation

1. Open `lazcomponenttray.lpk` in Lazarus trunk.
2. Choose **Use > Install** and rebuild the IDE.
3. Open a form in the designer.

With DockedFormEditor, the tray sits inside the designer tab. For floating forms, it appears in a separate window along the selected edge. Data modules keep their standard layout.

## Usage

Drag a non-visual component from the palette onto the tray. On an empty form, drop it on the header. Placing a component expands the tray and selects the new component.

When icons are hidden, drag a selection rectangle on the form to select controls, or drag across the tray to select components. Tab and Shift+Tab move between controls on the form.

Right-click a component for its editor and clipboard commands. Right-click the background for view, sorting, grouping and docking options.

The horizontal tray fits up to three rows before scrolling. Drag the divider to set a fixed height or double-click it to restore automatic sizing. Side trays remember their width separately. Use the header buttons to collapse or expand the tray and to show or hide icons on the form.

| Action | Shortcut |
| --- | --- |
| Move through the tray | Arrow keys, Home, End |
| Toggle an item | Ctrl+click |
| Select a range | Shift+click or Shift+arrow |
| Select all in the tray | Ctrl+A |
| Open the component editor | Double-click or Enter |
| Rename in place | F2, then Enter to save or Esc to cancel |
| Open the context menu | Shift+F10 |
| Cut, copy, paste | Ctrl+X, Ctrl+C, Ctrl+V |
| Delete | Del |
| Show or hide icons on the form | Ctrl+H |

Settings are saved in `lazcomponenttray.xml` in the Lazarus configuration directory.

## License

Copyright © 2026 Senecovian · [senecovian@gmail.com](mailto:senecovian@gmail.com)

[LGPL 2.1 or later with a linking exception](https://github.com/senecovian/LazDark/blob/main/LICENSE)
