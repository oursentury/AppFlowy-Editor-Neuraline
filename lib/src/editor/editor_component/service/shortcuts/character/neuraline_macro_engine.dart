import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:appflowy_editor/src/editor/block_component/table_block_component/table_cell_block_component.dart';

/// Neuraline Macro Engine
/// Transforms text blocks based on "Neural Commands" triggered by space
///
/// Command Set:
///   .text -> paragraph
///   .h1-.h6 -> heading (levels 1-6)
///   .bullet -> bulleted_list
///   .numbered -> numbered_list
///   .checkbox -> todo_list
///   .quote -> quote
///   .divide -> divider
///   .table -> table (2x2)
///   .image -> image (placeholder)
CharacterShortcutEvent buildNeuralineMacroEngine() {
  return CharacterShortcutEvent(
    key: 'neuraline_macro_engine',
    character: ' ',
    handler: (EditorState editorState) async {
      final selection = editorState.selection;
      if (selection == null || !selection.isCollapsed) {
        return Future.value(false);
      }

      final position = selection.start;
      final node = editorState.getNodeAtPath(position.path);
      if (node == null) {
        return Future.value(false);
      }

      // Get the delta (text content) of the current node
      final delta = node.delta;
      if (delta == null) {
        return Future.value(false);
      }

      // Get text before cursor
      final textBeforeCursor =
          delta.toPlainText().substring(0, position.offset);

      // Check if command is at start of line or after a space
      final commandMatch =
          RegExp(r'(^|\s)(\.[a-zA-Z0-9]+)$').firstMatch(textBeforeCursor);
      if (commandMatch == null) {
        return Future.value(false);
      }

      // Get the command (without the leading space or at start)
      final command = commandMatch.group(2)!.toLowerCase();

      // Determine new node type based on command
      final result = _getNodeTypeFromCommand(command);
      if (result == null) {
        return Future.value(false);
      }

      // Calculate how many characters to delete (the command + leading space if any)
      final startOfCommand = commandMatch.start;
      final charsToDelete = position.offset - startOfCommand;

      // Get the node to transform
      final nodeToTransform = editorState.getNodeAtPath(position.path);
      if (nodeToTransform == null) {
        return Future.value(false);
      }

      // Build the new node with transformed type
      // Get remaining text after the command (for potential inline usage)
      final textAfterCommand = delta.toPlainText().substring(charsToDelete);

      // Handle delete block command (.d or .delete)
      if (result.type == 'NEURALINE_DELETE_BLOCK') {
        final transaction = editorState.transaction;
        // Just delete and replace with empty paragraph
        transaction.deleteNode(nodeToTransform);
        transaction.insertNode(nodeToTransform.path, paragraphNode());
        transaction.afterSelection = Selection.collapsed(
          Position(path: nodeToTransform.path, offset: 0),
        );
        await editorState.apply(transaction);
        return Future.value(true);
      }

      // Handle delete table command (.td)
      if (result.type == 'NEURALINE_DELETE_TABLE') {
        final transaction = editorState.transaction;
        final inTableCell =
            nodeToTransform.parent?.type == TableCellBlockKeys.type;
        final tableNode =
            nodeToTransform.findParent((n) => n.type == TableBlockKeys.type);

        if (inTableCell && tableNode != null) {
          // Delete the entire table
          transaction.insertNode(tableNode.path, paragraphNode());
          transaction.deleteNode(tableNode);
          transaction.afterSelection = Selection.collapsed(
            Position(path: tableNode.path, offset: 0),
          );
          await editorState.apply(transaction);
          return Future.value(true);
        }
        return Future.value(false);
      }

      final newNodes = _buildNodesForTransformation(
        result.type,
        result.attributes,
        nodeToTransform,
        textAfterCommand,
      );

      // Create transaction: replace old node with new nodes
      final transaction = editorState.transaction;
      final insertPath = nodeToTransform.path;

      // Insert the new node(s) at the same path, then delete the old one
      transaction.insertNodes(insertPath, newNodes);
      transaction.deleteNode(nodeToTransform);

      // Set selection - for tables, go to first cell
      if (result.type == TableBlockKeys.type) {
        transaction.afterSelection = Selection.collapsed(
          Position(path: insertPath + [0, 0], offset: 0),
        );
      } else {
        transaction.afterSelection = Selection.collapsed(
          Position(path: insertPath, offset: 0),
        );
      }

      await editorState.apply(transaction);

      return Future.value(true);
    },
  );
}

/// Maps a command to the corresponding node type and attributes
/// Returns null if command not recognized
({String type, Map<String, dynamic> attributes})? _getNodeTypeFromCommand(
    String command) {
  switch (command) {
    case '.text':
      return (type: ParagraphBlockKeys.type, attributes: {});

    case '.h1':
      return (
        type: HeadingBlockKeys.type,
        attributes: {HeadingBlockKeys.level: 1}
      );

    case '.h2':
      return (
        type: HeadingBlockKeys.type,
        attributes: {HeadingBlockKeys.level: 2}
      );

    case '.h3':
      return (
        type: HeadingBlockKeys.type,
        attributes: {HeadingBlockKeys.level: 3}
      );

    case '.h4':
      return (
        type: HeadingBlockKeys.type,
        attributes: {HeadingBlockKeys.level: 4}
      );

    case '.h5':
      return (
        type: HeadingBlockKeys.type,
        attributes: {HeadingBlockKeys.level: 5}
      );

    case '.h6':
      return (
        type: HeadingBlockKeys.type,
        attributes: {HeadingBlockKeys.level: 6}
      );

    case '.bullet':
      return (type: BulletedListBlockKeys.type, attributes: {});

    case '.numbered':
      return (type: NumberedListBlockKeys.type, attributes: {});

    case '.checkbox':
      return (
        type: TodoListBlockKeys.type,
        attributes: {TodoListBlockKeys.checked: false}
      );

    case '.quote':
      return (type: QuoteBlockKeys.type, attributes: {});

    case '.divide':
      return (type: DividerBlockKeys.type, attributes: {});

    case '.table':
      return (
        type: TableBlockKeys.type,
        attributes: {
          TableBlockKeys.colsLen: 2,
          TableBlockKeys.rowsLen: 2,
          '_createCells': true,
        }
      );

    case '.delete':
    case '.d':
      // Delete immediate block only
      return (
        type: 'NEURALINE_DELETE_BLOCK',
        attributes: {},
      );

    case '.td':
      // Delete entire table (if inside table)
      return (
        type: 'NEURALINE_DELETE_TABLE',
        attributes: {},
      );

    case '.image':
      return (
        type: ImageBlockKeys.type,
        attributes: {
          ImageBlockKeys.url: 'NEURALINE_PICK_IMAGE',
          ImageBlockKeys.align: 'left',
        }
      );

    default:
      return null;
  }
}

/// Builds the new node(s) for transformation based on type
List<Node> _buildNodesForTransformation(
  String type,
  Map<String, dynamic> attributes,
  Node originalNode,
  String remainingText,
) {
  late final Node newNode;
  final delta = Delta()..insert(remainingText);

  switch (type) {
    case ParagraphBlockKeys.type:
      newNode = paragraphNode(
        delta: delta,
      );
      break;

    case HeadingBlockKeys.type:
      final level = attributes[HeadingBlockKeys.level] ?? 1;
      newNode = headingNode(
        level: level,
        delta: delta,
      );
      break;

    case BulletedListBlockKeys.type:
      newNode = bulletedListNode(
        delta: delta,
      );
      break;

    case NumberedListBlockKeys.type:
      newNode = numberedListNode(
        delta: delta,
      );
      break;

    case TodoListBlockKeys.type:
      final checked = attributes[TodoListBlockKeys.checked] ?? false;
      newNode = todoListNode(
        checked: checked,
        delta: delta,
      );
      break;

    case QuoteBlockKeys.type:
      {
        newNode = quoteNode(
          delta: delta,
        );
        break;
      }

    case DividerBlockKeys.type:
      {
        newNode = dividerNode();
        break;
      }

    case TableBlockKeys.type:
      {
        final colsLen = attributes[TableBlockKeys.colsLen] ?? 2;
        final rowsLen = attributes[TableBlockKeys.rowsLen] ?? 2;
        final createCells = attributes['_createCells'] == true;
        if (createCells) {
          final cellData = List.generate(
            rowsLen,
            (_) => List.filled(colsLen, ''),
          );
          newNode = TableNode.fromList(cellData).node;
        } else {
          newNode = Node(
            type: TableBlockKeys.type,
            attributes: {
              TableBlockKeys.colsLen: colsLen,
              TableBlockKeys.rowsLen: rowsLen,
            },
          );
        }
        break;
      }

    case ImageBlockKeys.type:
      {
        final url = attributes[ImageBlockKeys.url] ?? '';
        final align = attributes[ImageBlockKeys.align] ?? 'left';
        newNode = imageNode(url: url, align: align);
        break;
      }

    default:
      newNode = paragraphNode(
        delta: delta,
      );
  }

  return [
    newNode,
    if (originalNode.children.isNotEmpty) ...originalNode.children,
  ];
}
