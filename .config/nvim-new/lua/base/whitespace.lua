-- Whitespace highlights
local o = vim.o
-- Enable the list mode to show special characters.
o.list = true
-- Define the characters to use for specific whitespace types
o.listchars = {
  -- Tabs shown as a double arrow followed by a dot.
  tab = '»·',
  -- Leading spaces shown as a middle dot.
  lead = '·',
  -- Trailing spaces shown as a bullet point.
  trail = '•',
  -- End of line marker.
  eol = '↵',
  -- Non-breaking space marker.
  nbsp = '␣',
  -- Non-breaking space marker.
  multispace = '␣␣',
}
