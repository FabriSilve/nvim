# NOTE: read the docs because it explain how install the LSP `:SonarQubeInstallLsp`

return {
  "iamkarasik/sonarqube.nvim",
  -- enabled = false,
  config = function()
    -- Register the sonarlint LSP config for Neovim 0.11+
    if vim.lsp.config then
      vim.lsp.config('sonarlint', {
        cmd = { 'sonarlint-language-server', '-stdio' },
        filetypes = {
          'javascript', 'typescript',
          'html', 'css'
        },
        root_dir = vim.fs.root(0, { '.git', 'package.json', 'pom.xml', 'go.mod' }),
        single_file_support = true,
      })
    end

    require("sonarqube").setup({})
  end,
}
