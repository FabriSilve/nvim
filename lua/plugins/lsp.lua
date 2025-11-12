-- Helper function to check if a tool should be enabled
-- Checks both for config files and package.json dependencies
local function should_enable_tool(root_dir, config_patterns, package_names)
  -- Check for config files
  for _, pattern in ipairs(config_patterns) do
    local config_path = vim.fs.joinpath(root_dir, pattern)
    if vim.fn.filereadable(config_path) == 1 or vim.fn.isdirectory(config_path) == 1 then
      return true
    end
  end

  -- Check package.json for dependencies
  local package_json = vim.fs.joinpath(root_dir, "package.json")
  if vim.fn.filereadable(package_json) == 1 then
    local ok, decoded = pcall(vim.fn.json_decode, vim.fn.readfile(package_json))
    if ok and decoded then
      -- Check dependencies, devDependencies, and config fields
      for _, dep_type in ipairs({ "dependencies", "devDependencies", "peerDependencies" }) do
        if decoded[dep_type] then
          for _, pkg_name in ipairs(package_names) do
            if decoded[dep_type][pkg_name] then
              return true
            end
          end
        end
      end
      -- Check for inline config (e.g., "prettier" field in package.json)
      for _, pkg_name in ipairs(package_names) do
        if decoded[pkg_name] then
          return true
        end
      end
    end
  end

  return false
end

-- Helper function to check if Prettier should be enabled
local function should_enable_prettier(ctx)
  local root = vim.fs.root(ctx.buf, {
    ".prettierrc",
    ".prettierrc.json",
    ".prettierrc.yml",
    ".prettierrc.yaml",
    ".prettierrc.json5",
    ".prettierrc.js",
    ".prettierrc.cjs",
    ".prettierrc.mjs",
    ".prettierrc.toml",
    "prettier.config.js",
    "prettier.config.cjs",
    "prettier.config.mjs",
    "package.json",
  })

  if not root then
    return false
  end

  -- Check for config files
  local config_patterns = {
    ".prettierrc",
    ".prettierrc.json",
    ".prettierrc.yml",
    ".prettierrc.yaml",
    ".prettierrc.json5",
    ".prettierrc.js",
    ".prettierrc.cjs",
    ".prettierrc.mjs",
    ".prettierrc.toml",
    "prettier.config.js",
    "prettier.config.cjs",
    "prettier.config.mjs",
  }

  for _, pattern in ipairs(config_patterns) do
    local config_path = vim.fs.joinpath(root, pattern)
    if vim.fn.filereadable(config_path) == 1 then
      return true
    end
  end

  -- Check package.json for prettier dependency or config
  local package_json = vim.fs.joinpath(root, "package.json")
  if vim.fn.filereadable(package_json) == 1 then
    local ok, decoded = pcall(vim.fn.json_decode, vim.fn.readfile(package_json))
    if ok and decoded then
      -- Check if prettier is in dependencies
      for _, dep_type in ipairs({ "dependencies", "devDependencies", "peerDependencies" }) do
        if decoded[dep_type] and decoded[dep_type]["prettier"] then
          return true
        end
      end
      -- Check for prettier config in package.json
      if decoded["prettier"] then
        return true
      end
    end
  end

  return false
end

return {
  -- LSP Configuration
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        biome = {},
        eslint = {},
      },
      setup = {
        biome = function(_, opts)
          local util = require("lspconfig.util")
          local root = util.root_pattern("biome.json", "package.json", ".git")(vim.fn.getcwd()) or vim.fn.getcwd()

          -- Check if Biome should be enabled (hybrid approach)
          if not should_enable_tool(root, { "biome.json", "biome.jsonc" }, { "@biomejs/biome", "biome" }) then
            return false
          end

          local local_biome = vim.fs.joinpath(root, "node_modules", ".bin", "biome")

          if vim.fn.filereadable(local_biome) == 1 then
            opts.cmd = { local_biome, "lsp-proxy" }
          else
            -- Fallback to Mason-installed biome
            opts.cmd = { "biome", "lsp-proxy" }
          end

          opts.root_dir = util.root_pattern("biome.json", "biome.jsonc", ".git")
          require("lspconfig").biome.setup(opts)
          return true
        end,
        eslint = function(_, opts)
          local util = require("lspconfig.util")
          local root = util.root_pattern(
            ".eslintrc",
            ".eslintrc.js",
            ".eslintrc.cjs",
            ".eslintrc.yaml",
            ".eslintrc.yml",
            ".eslintrc.json",
            "eslint.config.js",
            "eslint.config.mjs",
            "eslint.config.cjs",
            "package.json",
            ".git"
          )(vim.fn.getcwd()) or vim.fn.getcwd()

          -- Check if ESLint should be enabled (hybrid approach)
          local config_patterns = {
            ".eslintrc",
            ".eslintrc.js",
            ".eslintrc.cjs",
            ".eslintrc.yaml",
            ".eslintrc.yml",
            ".eslintrc.json",
            "eslint.config.js",
            "eslint.config.mjs",
            "eslint.config.cjs",
          }
          if not should_enable_tool(root, config_patterns, { "eslint" }) then
            return false
          end

          -- Don't override the cmd - let LazyVim use vscode-eslint-language-server
          -- The language server will automatically use the local node_modules eslint

          opts.root_dir = util.root_pattern(
            ".eslintrc",
            ".eslintrc.js",
            ".eslintrc.cjs",
            ".eslintrc.yaml",
            ".eslintrc.yml",
            ".eslintrc.json",
            "eslint.config.js",
            "eslint.config.mjs",
            "eslint.config.cjs",
            "package.json",
            ".git"
          )
          require("lspconfig").eslint.setup(opts)
          return true
        end,
      },
    },
  },

  -- Conform (Formatter) Configuration
  {
    "stevearc/conform.nvim",
    opts = function(_, opts)
      opts.formatters_by_ft = opts.formatters_by_ft or {}
      opts.formatters = opts.formatters or {}

      -- Configure prettier to use local installation
      opts.formatters.prettier = function(bufnr)
        local util = require("lspconfig.util")
        -- Find monorepo root or project root
        local root = util.root_pattern("yarn.lock", "package.json", ".git")(vim.api.nvim_buf_get_name(bufnr))
          or vim.fn.getcwd()

        -- Try multiple paths in order of preference
        local prettier_paths = {
          -- 1. Monorepo root prettier (actual CLI)
          vim.fs.joinpath(root, "node_modules", "prettier", "bin", "prettier.cjs"),
          -- 2. Monorepo root .bin wrapper
          vim.fs.joinpath(root, "node_modules", ".bin", "prettier"),
          -- 3. Local prettier (actual CLI)
          vim.fs.joinpath(vim.fn.getcwd(), "node_modules", "prettier", "bin", "prettier.cjs"),
          -- 4. Local .bin wrapper
          vim.fs.joinpath(vim.fn.getcwd(), "node_modules", ".bin", "prettier"),
        }

        for _, path in ipairs(prettier_paths) do
          if vim.fn.filereadable(path) == 1 then
            return {
              command = path,
            }
          end
        end

        -- Fallback to global prettier
        return {
          command = "prettier",
        }
      end

      -- Configure prettierd to use local installation
      opts.formatters.prettierd = function(bufnr)
        local util = require("lspconfig.util")
        -- Find monorepo root or project root
        local root = util.root_pattern("yarn.lock", "package.json", ".git")(vim.api.nvim_buf_get_name(bufnr))
          or vim.fn.getcwd()

        -- Try multiple paths in order of preference
        local prettierd_paths = {
          -- 1. Monorepo root prettierd
          vim.fs.joinpath(root, "node_modules", ".bin", "prettierd"),
          -- 2. Local prettierd
          vim.fs.joinpath(vim.fn.getcwd(), "node_modules", ".bin", "prettierd"),
        }

        for _, path in ipairs(prettierd_paths) do
          if vim.fn.filereadable(path) == 1 then
            return {
              command = path,
            }
          end
        end

        -- Fallback to global prettierd
        return {
          command = "prettierd",
        }
      end

      -- File types that would use prettier
      local prettier_filetypes = {
        "javascript",
        "javascriptreact",
        "typescript",
        "typescriptreact",
        "vue",
        "css",
        "scss",
        "less",
        "html",
        "json",
        "jsonc",
        "yaml",
        "markdown",
        "markdown.mdx",
        "graphql",
        "handlebars",
      }

      -- For each prettier filetype, wrap the formatters with conditional logic
      for _, ft in ipairs(prettier_filetypes) do
        if opts.formatters_by_ft[ft] then
          local has_prettier = false
          local original_formatters = opts.formatters_by_ft[ft]

          -- Check if prettier is in the formatter list
          for _, formatter in ipairs(original_formatters) do
            if formatter == "prettier" or formatter == "prettierd" then
              has_prettier = true
              break
            end
          end

          if has_prettier then
            -- Replace with conditional version
            opts.formatters_by_ft[ft] = function(bufnr)
              local formatters = {}

              -- Add non-prettier formatters first
              for _, formatter in ipairs(original_formatters) do
                if formatter ~= "prettier" and formatter ~= "prettierd" and type(formatter) ~= "function" then
                  table.insert(formatters, formatter)
                end
              end

              -- Add prettier only if conditions are met
              if should_enable_prettier({ buf = bufnr }) then
                table.insert(formatters, "prettierd")
                table.insert(formatters, "prettier")
              end

              return formatters
            end
          end
        end
      end

      return opts
    end,
  },
}
