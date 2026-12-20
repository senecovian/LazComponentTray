# LazComponentTray

A dockable Lazarus IDE window for managing non-visual components such as timers, menus, image lists and datasets. Selecting a component in the tray also selects it in the Object Inspector.

## Installation

1. Open `lazcomponenttray.lpk` in Lazarus trunk.
2. Choose **Use > Install** and rebuild the IDE.
3. Open a form in the designer.

Open or reopen the tray through **View > Component Tray**. Dock it below the form designer or leave it floating. Docking, resizing and window placement are managed by the IDE. AnchorDocking is not required.

## Usage

Select a non-visual component in the palette and click the tray, or drag it onto the tray. New components are selected automatically. Components inserted through the tray use available design-time positions where possible.

Right-click a component to access its editor, rename it or use clipboard commands. Right-click the background for display options.

- Views: Icons, Small Icons, Details.
- Sort by creation order, name, type, or type and name.
- Group by type, category or package.
- Filter the component palette to non-visual components.
- Show or hide non-visual component icons on the form.

Closing the tray restores the designer's original icon visibility. Sorting, grouping and resizing the tray do not change component positions on the form.

## Shortcuts

| Action | Shortcut |
| --- | --- |
| Navigate | Arrow keys, Home, End |
| Toggle selection | Ctrl+click |
| Select a range | Shift+click or Shift+arrow |
| Select all | Ctrl+A |
| Open component editor | Double-click or Enter |
| Rename | F2 |
| Context menu | Shift+F10 |
| Cut, copy, paste | Ctrl+X, Ctrl+C, Ctrl+V |
| Delete | Del |
| Toggle icons on form | Ctrl+H |

Tray preferences are stored in `lazcomponenttray.xml` in the Lazarus configuration directory.

## License

Copyright © 2026 Senecovian · [senecovian@gmail.com](mailto:senecovian@gmail.com)

[LGPL 2.1 or later with a linking exception](LICENSE)
