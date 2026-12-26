; Replaces the grammar's own indents, which use captures that Neovim ignores.
[
  (manifest_item)
  (struct_item)
  (enum_item)
  (trait_item)
  (impl_item)
  (service_item)
  (layer_item)
  (block)
  (match_expr)
  (catch_expr)
  (construct_expr)
  (list_expr)
  (tuple_expr)
  (parameters)
  (brace_list)
] @indent.begin

; Attributes sit on their own line before an item; keep the item at column 0.
(struct_item [(attribute "@" @indent.zero) (visibility _ @indent.zero) "struct" @indent.zero])
(enum_item [(attribute "@" @indent.zero) (visibility _ @indent.zero) "enum" @indent.zero])
(trait_item [(attribute "@" @indent.zero) (visibility _ @indent.zero) "trait" @indent.zero])
(impl_item [(attribute "@" @indent.zero) (visibility _ @indent.zero) "impl" @indent.zero])
(service_item [(attribute "@" @indent.zero) (visibility _ @indent.zero) "service" @indent.zero])
(layer_item [(attribute "@" @indent.zero) (visibility _ @indent.zero) "layer" @indent.zero])
(struct_item "linear" @indent.zero)
(enum_item "linear" @indent.zero)
(service_item ["extern" "shareable"] @indent.zero)

[
  "}"
  "]"
  ")"
] @indent.branch @indent.end

[
  (block_string)
  (raw_string)
] @indent.auto
