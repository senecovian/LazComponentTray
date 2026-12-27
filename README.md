# LazComponentTray

A component tray for the Lazarus form designer. It appears once the form has a non-visual component. It sits at the bottom of the Designer tab and gives non-visual components (timers, menus, image lists, datasets, etc.) a place of their own instead of cluttering up the form.

Selecting a component in the tray also selects it in the Object Inspector.

![Screenshot](docs/screenshot.png)

## Installation

Requires Lazarus trunk. Works with the docked and the undocked form designer.

1. Open `lazcomponenttray.lpk` in Lazarus.
2. Select **Use > Install** and rebuild the IDE.
3. Open a form in the designer.

## Usage

To add a component, select it from the component palette and click anywhere in the tray. You can also drag it directly onto the tray. Newly added components are selected automatically.

Right-click a component to open its editor, rename it, cut, copy or paste. Right-click an empty area of the tray to change how components are displayed.

The tray supports:

- Collapsing to a single icon in the bottom corner opposite the search box side, with the **Collapse** button beside the search box or **Collapse to Icon** in the context menu. The options button next to it opens the same menu. Both sit on the side opposite the search box. Tick **Collapse by Default** to open every form collapsed. With an undocked designer the tray floats below the form window.
- Searching by component name or class. The search box sits above the components at a compact width. Drag the grip at its end to resize it, or double-click the grip to switch between compact and full width. A compact box can sit on the left, or on the right with **Search Box > On Right** in the context menu. The filter button clears it. Typing while the tray has focus searches right away. Untick **Search Box > Show** in the context menu to turn searching off.
- Reordering by drag and drop, including a multiple selection. This changes the creation order saved in the form file.
- Icons, Small Icons and Details views.
- Sorting by creation order, name, type, or type and name.
- Grouping by type, category or package.
- Filtering the component palette to show only non-visual components.
- Hiding non-visual component icons on the form.

Drag the top edge of the tray to resize it, or double-click it to fit the contents.

The tray is only visible on the Designer tab. You can turn it on or off from **View > Component Tray**.

Dragging in a sorted view saves the order shown on screen, applies the move and switches **Sort by** to **Creation Order**. While a search is active, only the listed components are rearranged. Turn on **Sort by > Lock Sort Order** in the context menu to keep the sort and block dragging in sorted views. With grouping on, components move only within their group. Inherited components cannot be reordered, and a reorder cannot be undone with Ctrl+Z.

Sorting, grouping and resizing have no effect on component positions on the form. Turning off the tray restores the designer's original icon visibility.

## Keyboard shortcuts

| Action | Shortcut |
| --- | --- |
| Navigate | Arrow keys, Home, End |
| Toggle selection | Ctrl+Click |
| Select a range | Shift+Click or Shift+Arrow |
| Select all | Ctrl+A |
| Open component editor | Double-click or Enter |
| Rename | F2 |
| Context menu | Shift+F10 |
| Cut, copy, paste | Ctrl+X, Ctrl+C, Ctrl+V |
| Delete | Del |
| Show/hide icons on form | Ctrl+H |
| Delete the previous word in the search box | Ctrl+Backspace |

## Settings

The tray remembers its height, visibility, search box visibility, width and side, the sort lock the collapsed state and the collapse default between sessions. Preferences are saved in `lazcomponenttray.xml` in the Lazarus configuration directory.

## License

Copyright © 2026 Senecovian · [senecovian@gmail.com](mailto:senecovian@gmail.com)

[LGPL 2.1 or later with a linking exception](LICENSE)
