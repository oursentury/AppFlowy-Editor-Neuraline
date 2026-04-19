import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:appflowy_editor/src/editor/block_component/heading_block_component/heading_command_shortcut.dart';
import 'package:appflowy_editor/src/editor/util/platform_extension.dart';

/// Neuraline: Helper for table newline behavior
import 'package:appflowy_editor/src/editor/editor_component/service/shortcuts/command/backspace_command.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Neuraline: Insert new paragraph on Enter (instead of same block type)
final CharacterShortcutEvent neuralineInsertNewParagraph =
    CharacterShortcutEvent(
  key: 'neuraline_insert_paragraph',
  character: '\n',
  handler: (editorState) async {
    final selection = editorState.selection;
    if (selection == null || !selection.isCollapsed) {
      return false;
    }

    final node = editorState.getNodeAtPath(selection.end.path);
    if (node == null) {
      return false;
    }

    // Only intercept if in a block type that normally preserves type
    final preserveTypeBlocks = [
      HeadingBlockKeys.type,
      QuoteBlockKeys.type,
      BulletedListBlockKeys.type,
      NumberedListBlockKeys.type,
    ];

    if (!preserveTypeBlocks.contains(node.type)) {
      return false;
    }

    final transaction = editorState.transaction;
    final delta = node.delta;
    final position = selection.start;

    // Delete text after cursor in current node
    if (delta != null && position.offset < delta.length) {
      transaction.deleteText(
        node,
        position.offset,
        delta.length - position.offset,
      );
    }

    // Delete children if any
    if (node.children.isNotEmpty) {
      transaction.deleteNodes(node.children);
    }

    // Get remaining content for new paragraph
    final slicedDelta = delta == null ? Delta() : delta.slice(position.offset);

    // Insert new paragraph with remaining content
    final newNode = paragraphNode(
      delta: slicedDelta,
    );
    transaction.insertNode(
      position.path.next,
      newNode,
    );
    transaction.afterSelection = Selection.collapsed(
      Position(path: position.path.next, offset: 0),
    );
    await editorState.apply(transaction);
    return true;
  },
);

final CommandShortcutEvent neuralineInsertParagraphAfterBlockCommand =
    CommandShortcutEvent(
  key: 'neuraline_insert_paragraph_after_block',
  getDescription: () => 'Insert paragraph after selected block',
  command: 'enter',
  handler: (editorState) {
    final selection = editorState.selection;
    if (selection == null) {
      return KeyEventResult.ignored;
    }

    final isBlockSelection = editorState.selectionType == SelectionType.block;
    final node = editorState.getNodeAtPath(selection.start.path);
    if (node == null) {
      return KeyEventResult.ignored;
    }

    final isNonTextBlockSelection =
        selection.isCollapsed &&
        node.delta == null &&
        node.type != TableBlockKeys.type &&
        node.type != TableCellBlockKeys.type;

    if (!isBlockSelection && !isNonTextBlockSelection) {
      return KeyEventResult.ignored;
    }

    final insertedPath = node.path.next;
    final transaction = editorState.transaction
      ..insertNode(insertedPath, paragraphNode())
      ..afterSelection = Selection.collapsed(
        Position(path: insertedPath, offset: 0),
      )
      ..customSelectionType = SelectionType.inline
      ..selectionExtraInfo = {};

    editorState.apply(transaction);
    return KeyEventResult.handled;
  },
);

const standardBlockComponentConfiguration = BlockComponentConfiguration();

final Map<String, BlockComponentBuilder> standardBlockComponentBuilderMap = {
  PageBlockKeys.type: PageBlockComponentBuilder(),
  ParagraphBlockKeys.type: ParagraphBlockComponentBuilder(
    configuration: standardBlockComponentConfiguration.copyWith(
      placeholderText: (_) => PlatformExtension.isDesktopOrWeb
          ? AppFlowyEditorL10n.current.slashPlaceHolder
          : ' ',
    ),
  ),
  TodoListBlockKeys.type: TodoListBlockComponentBuilder(
    configuration: standardBlockComponentConfiguration.copyWith(
      placeholderText: (_) => AppFlowyEditorL10n.current.toDoPlaceholder,
    ),
    toggleChildrenTriggers: [
      LogicalKeyboardKey.shift,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.shiftRight,
    ],
  ),
  BulletedListBlockKeys.type: BulletedListBlockComponentBuilder(
    configuration: standardBlockComponentConfiguration.copyWith(
      placeholderText: (_) => AppFlowyEditorL10n.current.listItemPlaceholder,
    ),
  ),
  NumberedListBlockKeys.type: NumberedListBlockComponentBuilder(
    configuration: standardBlockComponentConfiguration.copyWith(
      placeholderText: (_) => AppFlowyEditorL10n.current.listItemPlaceholder,
    ),
  ),
  QuoteBlockKeys.type: QuoteBlockComponentBuilder(
    configuration: standardBlockComponentConfiguration.copyWith(
      placeholderText: (_) => AppFlowyEditorL10n.current.quote,
    ),
  ),
  HeadingBlockKeys.type: HeadingBlockComponentBuilder(
    configuration: standardBlockComponentConfiguration.copyWith(
      placeholderText: (node) =>
          'Heading ${node.attributes[HeadingBlockKeys.level]}',
    ),
  ),
  ImageBlockKeys.type: ImageBlockComponentBuilder(),
  DividerBlockKeys.type: DividerBlockComponentBuilder(
    configuration: standardBlockComponentConfiguration.copyWith(
      padding: (node) => const EdgeInsets.symmetric(vertical: 8.0),
    ),
  ),
  TableBlockKeys.type: TableBlockComponentBuilder(),
  TableCellBlockKeys.type: TableCellBlockComponentBuilder(),
};

// Neuraline: Custom character shortcuts (with markdown, without slash command)
final List<CharacterShortcutEvent> neuralineCharacterShortcutEvents = [
  // Neuraline: always create paragraph on enter
  neuralineInsertNewParagraph,

  // '\n'
  insertNewLineAfterBulletedList,
  insertNewLineAfterTodoList,
  insertNewLineAfterNumberedList,
  insertNewLineAfterHeading,
  insertNewLine,

  // bulleted list
  formatAsteriskToBulletedList,
  formatMinusToBulletedList,

  // numbered list
  formatNumberToNumberedList,

  // quote
  formatDoubleQuoteToQuote,

  // heading
  formatSignToHeading,

  // checkbox
  formatEmptyBracketsToUncheckedBox,
  formatHyphenEmptyBracketsToUncheckedBox,
  formatFilledBracketsToCheckedBox,
  formatHyphenFilledBracketsToCheckedBox,

  // divider
  convertMinusesToDivider,
  convertStarsToDivider,
  convertUnderscoreToDivider,

  // markdown syntax
  ...markdownSyntaxShortcutEvents,

  // convert => to arrow
  formatGreaterEqual,

  // Neuraline macro commands
  buildNeuralineMacroEngine(),
];

final List<CharacterShortcutEvent> standardCharacterShortcutEvents = [
  // Neuraline: always create paragraph on enter (even in headings) - RUNS FIRST
  neuralineInsertNewParagraph,

  // '\n'
  insertNewLineAfterBulletedList,
  insertNewLineAfterTodoList,
  insertNewLineAfterNumberedList,
  insertNewLineAfterHeading,
  insertNewLine,

  // bulleted list
  formatAsteriskToBulletedList,
  formatMinusToBulletedList,

  // numbered list
  formatNumberToNumberedList,

  // quote
  formatDoubleQuoteToQuote,

  // heading
  formatSignToHeading,

  // checkbox
  // format unchecked box, [] or -[]
  formatEmptyBracketsToUncheckedBox,
  formatHyphenEmptyBracketsToUncheckedBox,

  // format checked box, [x] or -[x]
  formatFilledBracketsToCheckedBox,
  formatHyphenFilledBracketsToCheckedBox,

  // slash
  slashCommand,

  // divider
  convertMinusesToDivider,
  convertStarsToDivider,
  convertUnderscoreToDivider,

  // markdown syntax
  ...markdownSyntaxShortcutEvents,

  // convert => to arrow
  formatGreaterEqual,
];

final List<CommandShortcutEvent> standardCommandShortcutEvents = [
  // undo, redo
  undoCommand,
  redoCommand,

  // enter on selected non-text blocks
  ...tableCommands,
  neuralineInsertParagraphAfterBlockCommand,

  // backspace
  convertToParagraphCommand,
  backspaceCommand,
  neuralineDeleteTableCommand,
  deleteLeftWordCommand,
  deleteLeftSentenceCommand,

  //delete
  deleteCommand,
  deleteRightWordCommand,

  // arrow keys
  ...arrowLeftKeys,
  ...arrowRightKeys,
  ...arrowUpKeys,
  ...arrowDownKeys,

  //
  homeCommand,
  endCommand,

  //
  toggleTodoListCommand,
  ...toggleMarkdownCommands,
  ...toggleHeadingCommands,
  toggleHighlightCommand,
  showLinkMenuCommand,
  openInlineLinkCommand,
  openLinksCommand,

  //
  indentCommand,
  outdentCommand,

  //
  exitEditingCommand,

  //
  pageUpCommand,
  pageDownCommand,

  //
  selectAllCommand,

  // copy paste and cut
  copyCommand,
  ...pasteCommands,
  cutCommand,
];
