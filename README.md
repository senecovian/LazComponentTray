# LazComponentTray

A component tray for the Lazarus form designer.

![Screenshot](docs/screenshot.png)

## Installation

Requires Lazarus trunk. Supports both docked and undocked form designers.

1. Open `lazcomponenttray.lpk` in Lazarus.
2. Select **Use > Install** and rebuild the IDE.
3. Open a form in the designer.

## Usage

Add components by selecting them from the component palette and clicking or dragging them into the tray. Newly added components are selected automatically.

Right-click a component to open its editor or access rename, cut, copy, and paste commands. Right-click an empty area to access tray settings.

### Features

- **Collapse:** Minimize the tray to an icon. Use the Collapse button or the context menu. Enable **Collapse by Default** to start every form collapsed.
- **Search:** Filter components by name or class. Resize the search box using its grip, or double-click the grip to toggle between compact and full width. The context menu controls its visibility and position.
- **Reordering:** Drag components to change their creation order, including multiple selections.
- **Views:** Choose between Icons, Small Icons, and Details.
- **Sorting:** Sort by creation order, name, type, or type and name.
- **Grouping:** Group components by type, category, or package.
- **Palette filtering:** Show only non-visual components in the component palette.
- **Form icons:** Hide non-visual component icons from the form.

Drag the tray's top edge to resize it, or double-click the edge to fit its contents.

The tray is available only on the Designer tab. Toggle it through **View > Component Tray**.

### Reordering behavior

Dragging in a sorted view switches **Sort by** to **Creation Order** and saves the displayed order. When searching, only matching components are rearranged.

Enable **Sort by > Lock Sort Order** to preserve the current sort and disable dragging in sorted views. With grouping enabled, components can only move within their group.

Inherited components cannot be reordered. Reordering cannot be undone with Ctrl+Z.

Sorting, grouping, and resizing do not affect component positions on the form. Disabling the tray restores the designer's original icon visibility.

## Keyboard shortcuts

| Action | Shortcut |
| --- | --- |
| Navigate | Arrow keys, Home, End |
| Toggle selection | Ctrl+Click |
| Select range | Shift+Click, Shift+Arrow |
| Select all | Ctrl+A |
| Open component editor | Double-click, Enter |
| Rename | F2 |
| Context menu | Shift+F10 |
| Cut, copy, paste | Ctrl+X, Ctrl+C, Ctrl+V |
| Delete | Del |
| Toggle form icons | Ctrl+H |
| Delete previous word in search | Ctrl+Backspace |

## Settings

Preferences are saved in `lazcomponenttray.xml` in the Lazarus configuration directory.

The tray remembers its height, visibility, search box settings, sort lock, collapsed state, and collapse default.

## License

Copyright © 2026 Senecovian · [senecovian@gmail.com](mailto:senecovian@gmail.com)

[LGPL 2.1 or later with a linking exception](LICENSE)
