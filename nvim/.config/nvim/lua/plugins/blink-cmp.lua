return {
  "saghen/blink.cmp",
  opts = {
    -- disable completion in yaml buffers
    -- note: blink.cmp calls enabled() with no args; read the current buffer
    enabled = function()
      return vim.bo.filetype ~= "yaml"
    end,
  },
}
