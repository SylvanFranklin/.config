; extends

; Map the grammar's editor-neutral captures to Neovim groups.
(doc_comment) @comment.documentation @spell
(line_comment) @spell
(self) @variable.builtin
(variant name: (_) @constructor)
(namespace_item [(identifier) (raw_identifier)] @module)

"fn" @keyword.function
"return" @keyword.return
["if" "else" "match"] @keyword.conditional
["loop" "while" "for" "continue" "break"] @keyword.repeat
["struct" "enum" "trait" "type" "service"] @keyword.type
