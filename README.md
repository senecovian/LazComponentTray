# LazComponentTray

A tray for non-visual components in the Lazarus form designer, docked or undocked.

![Screenshot](docs/screenshot.png)

## Install

Requires Lazarus trunk.

1. Open `lazcomponenttray.lpk`.
2. Choose **Use > Install** and rebuild the IDE.

## Use

The tray appears once a form has a non-visual component. Show or hide it with **View > Component Tray**.

- **Search:** click the tray and type. Drag either edge of the search box to resize it.
- **Reorder:** drag components. The order is saved in the form file.
- **Collapse:** shrink the tray to one icon. Click the icon to expand it.
- **Edit:** right-click a component to open its editor, rename, cut, copy, paste or delete.
- **Options:** change view, sorting, grouping, search box position, form icons and palette filtering.
- **Resize:** drag the tray's edge, or double-click it to fit.

Reordering a sorted view switches it to **Creation Order** unless **Sort by > Lock Sort Order** is on. With grouping, components stay in their group. Inherited components cannot be moved, and reordering cannot be undone.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| Arrows, Home, End | Navigate |
| Ctrl+Click, Shift+Click, Shift+Arrows, Ctrl+A | Multi-select |
| Enter, double-click | Open component editor |
| F2 | Rename |
| Del | Delete |
| Ctrl+X, Ctrl+C, Ctrl+V | Cut, copy, paste |
| Ctrl+H | Show or hide icons on the form |
| Shift+F10 | Context menu |
| Ctrl+Backspace | Delete the previous word in search |

## License

[LGPL 2.1 or later with a linking exception](LICENSE)

Copyright © 2026 Senecovian · [senecovian@gmail.com](mailto:senecovian@gmail.com)
