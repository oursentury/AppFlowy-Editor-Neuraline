import 'package:flutter/material.dart';

import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:appflowy_editor/src/editor/block_component/table_block_component/table_cell_block_component.dart';

/// Backspace key event.
///
/// - support
///   - desktop
///   - web
///   - mobile
///
final CommandShortcutEvent backspaceCommand = CommandShortcutEvent(
  key: 'backspace',
  getDescription: () => AppFlowyEditorL10n.current.cmdDeleteLeft,
  command: 'backspace, shift+backspace',
  handler: _backspaceCommandHandler,
);

/// Neuraline: Delete table when Delete key is pressed in empty first cell
final CommandShortcutEvent neuralineDeleteTableCommand = CommandShortcutEvent(
  key: 'neuraline_delete_table',
  getDescription: () => 'Delete table',
  command: 'delete',
  handler: _neuralineDeleteTableHandler,
);

KeyEventResult _neuralineDeleteTableHandler(editorState) {
  final selection = editorState.selection;
  if (selection == null || !selection.isCollapsed) {
    return KeyEventResult.ignored;
  }

  final position = selection.start;

  // Get node
  Node? node = editorState.getNodeAtPath(position.path);
  if (node == null) {
    // Try previous path
    node = editorState.getNodeAtPath(position.path.previous);
  }
  if (node == null) {
    return KeyEventResult.ignored;
  }

  // Check if we're at the start of a table cell
  AppFlowyEditorLog.editor.debug(
      'Neuraline delete table: node type = ${node.type}, offset = ${position.offset}');

  if (node.type != TableCellBlockKeys.type) {
    return KeyEventResult.ignored;
  }

  // Must be at start of cell AND cell must be empty
  if (position.offset != 0) {
    return KeyEventResult.ignored;
  }

  // Check if cell is empty (no text content)
  final cellDelta = node.delta;
  if (cellDelta != null && cellDelta.isNotEmpty) {
    return KeyEventResult.ignored;
  }

  // Also check if cell has children (would indicate nested content)
  if (node.children.isNotEmpty) {
    return KeyEventResult.ignored;
  }

  final tableNode = node.findParent((n) => n.type == TableBlockKeys.type);
  if (tableNode == null) {
    return KeyEventResult.ignored;
  }

  // Check if this is the first cell (row 0, col 0)
  final rowPos = node.attributes[TableCellBlockKeys.rowPosition];
  final colPos = node.attributes[TableCellBlockKeys.colPosition];
  AppFlowyEditorLog.editor
      .debug('Neuraline delete table: rowPos = $rowPos, colPos = $colPos');

  if (rowPos == 0 && colPos == 0) {
    AppFlowyEditorLog.editor.debug('Neuraline delete table: deleting table');
    final transaction = editorState.transaction
      ..insertNode(tableNode.path, paragraphNode())
      ..deleteNode(tableNode)
      ..afterSelection = Selection.collapsed(
        Position(path: tableNode.path, offset: 0),
      );
    editorState.apply(transaction);
    return KeyEventResult.handled;
  }

  return KeyEventResult.ignored;
}

CommandShortcutEventHandler _backspaceCommandHandler = (editorState) {
  final selection = editorState.selection;
  final selectionType = editorState.selectionType;

  if (selection == null) {
    return KeyEventResult.ignored;
  }

  final reason = editorState.selectionUpdateReason;

  if (selectionType == SelectionType.block) {
    return _backspaceInBlockSelection(editorState);
  } else if (selection.isCollapsed) {
    return _backspaceInCollapsedSelection(editorState);
  } else if (reason == SelectionUpdateReason.selectAll) {
    return _backspaceInSelectAll(editorState);
  } else {
    return _backspaceInNotCollapsedSelection(editorState);
  }
};

/// Handle backspace key event when selection is collapsed.
CommandShortcutEventHandler _backspaceInCollapsedSelection = (editorState) {
  final selection = editorState.selection;
  if (selection == null || !selection.isCollapsed) {
    return KeyEventResult.ignored;
  }

  final position = selection.start;
  final node = editorState.getNodeAtPath(position.path);
  if (node == null) {
    return KeyEventResult.ignored;
  }

  final transaction = editorState.transaction;

  // delete the entire node if the delta is empty
  if (node.delta == null) {
    transaction.deleteNode(node);
    transaction.afterSelection = Selection.collapsed(
      Position(
        path: position.path,
        offset: 0,
      ),
    );
    editorState.apply(transaction);

    return KeyEventResult.handled;
  }

  // Why do we use prevRunPosition instead of the position start offset?
  // Because some character's length > 1, for example, emoji.
  final index = node.delta!.prevRunePosition(position.offset);

  if (index < 0) {
    // move this node to it's parent in below case.
    // the node's next is null
    // and the node's children is empty
    if (node.next == null &&
        node.children.isEmpty &&
        node.parent?.parent != null &&
        node.parent?.delta != null) {
      final path = node.parent!.path.next;
      transaction
        ..deleteNode(node)
        ..insertNode(path, node)
        ..afterSelection = Selection.collapsed(
          Position(
            path: path,
            offset: 0,
          ),
        );
    } else {
      // If the deletion crosses columns and starts from the beginning position
      // skip the node deletion process
      // otherwise it will cause an error in table rendering.
      AppFlowyEditorLog.editor.debug(
          'Checking cell backspace: parent=${node.parent?.type}, offset=$position.offset, delta=${node.delta}');

      if (node.parent?.type == TableCellBlockKeys.type &&
          position.offset == 0) {
        AppFlowyEditorLog.editor
            .debug('In table cell at start - evaluating delete');
        final rowPos = node.attributes[TableCellBlockKeys.rowPosition];
        final colPos = node.attributes[TableCellBlockKeys.colPosition];

        // Check cell content via toPlainText()
        final cellText = node.delta?.toPlainText() ?? '';
        AppFlowyEditorLog.editor.debug(
            'Backspace in cell: row=$rowPos, col=$colPos, text="$cellText"');

        // NEURALINE: If first cell is empty, delete the entire table
        if (rowPos == 0 && colPos == 0 && cellText.isEmpty) {
          AppFlowyEditorLog.editor.debug('Deleting table from first cell!');
          final tableNode =
              node.findParent((n) => n.type == TableBlockKeys.type);
          if (tableNode != null) {
            transaction
              ..insertNode(tableNode.path, paragraphNode())
              ..deleteNode(tableNode)
              ..afterSelection = Selection.collapsed(
                Position(path: tableNode.path, offset: 0),
              );
            editorState.apply(transaction);
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.handled;
      }

      Node? tableParent =
          node.findParent((element) => element.type == TableBlockKeys.type);
      Node? prevTableParent;
      final prev = node.previousNodeWhere((element) {
        prevTableParent = element
            .findParent((element) => element.type == TableBlockKeys.type);
        // break if only one is in a table or they're in different tables
        return tableParent != prevTableParent ||
            // merge with the previous node contains delta.
            element.delta != null;
      });
      // table nodes should be deleted using the table menu
      // in-table paragraphs should only be deleted inside the table
      if (prev != null && tableParent == prevTableParent) {
        assert(prev.delta != null);
        transaction
          ..mergeText(prev, node)
          ..insertNodes(
            // insert children to previous node
            prev.path.next,
            node.children.toList(),
          )
          ..deleteNode(node)
          ..afterSelection = Selection.collapsed(
            Position(
              path: prev.path,
              offset: prev.delta!.length,
            ),
          );
      } else {
        // do nothing if there is no previous node contains delta.
        return KeyEventResult.ignored;
      }
    }
  } else {
    // Although the selection may be collapsed,
    //  its length may not always be equal to 1 because some characters have a length greater than 1.
    transaction.deleteText(
      node,
      index,
      position.offset - index,
    );
  }

  editorState.apply(transaction);

  return KeyEventResult.handled;
};

/// Handle backspace key event when selection is not collapsed.
CommandShortcutEventHandler _backspaceInNotCollapsedSelection = (editorState) {
  final selection = editorState.selection;
  if (selection == null || selection.isCollapsed) {
    return KeyEventResult.ignored;
  }
  editorState.deleteSelection(selection);

  return KeyEventResult.handled;
};

CommandShortcutEventHandler _backspaceInBlockSelection = (editorState) {
  final selection = editorState.selection;
  if (selection == null || editorState.selectionType != SelectionType.block) {
    return KeyEventResult.ignored;
  }
  final transaction = editorState.transaction;
  transaction.deleteNodesAtPath(selection.start.path);
  editorState
      .apply(transaction)
      .then((value) => editorState.selectionType = null);

  return KeyEventResult.handled;
};

CommandShortcutEventHandler _backspaceInSelectAll = (editorState) {
  final selection = editorState.selection;
  if (selection == null) {
    return KeyEventResult.ignored;
  }

  final transaction = editorState.transaction;
  final nodes = editorState.getNodesInSelection(selection);
  transaction.deleteNodes(nodes);

  // Insert a new paragraph node to avoid locking the editor
  transaction.insertNode(
    editorState.document.root.children.first.path,
    paragraphNode(),
  );
  transaction.afterSelection = Selection.collapsed(Position(path: [0]));

  editorState.apply(transaction);

  return KeyEventResult.handled;
};
