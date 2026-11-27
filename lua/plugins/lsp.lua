local signature = require("core.config").signature

local function vite_plus_root(bufnr)
  local package_json = vim.fs.find("package.json", {
    upward = true,
    path = vim.api.nvim_buf_get_name(bufnr),
  })[1]
  if not package_json then
    return nil
  end

  local file = io.open(package_json, "r")
  if not file then
    return nil
  end
  local content = file:read("*a")
  file:close()

  if content:match('"vite%-plus"%s*:') then
    return vim.fs.dirname(package_json)
  end
  return nil
end

local frontend_formatter = function(bufnr)
  local root = vim.fs.root
  if root(bufnr, "dprint.json") then
    return { "dprint" }
  elseif root(bufnr, { ".prettierrc", ".prettierrc.json", ".prettierrc.js", "prettier.config.js" }) then
    return { "prettier", stop_after_first = true }
  elseif vite_plus_root(bufnr) then
    return { "vite_plus_oxfmt" }
  elseif root(bufnr, { ".oxfmtrc.json", ".oxfmtrc.jsonc", "oxfmt.config.ts" }) then
    return { "oxfmt" }
  elseif root(bufnr, { "eslint.config.js", "eslint.config.mjs" }) then
    return {}
  end
  return { "prettier", stop_after_first = true }
end
local conform = {
  "stevearc/conform.nvim",
  event = { "BufWritePre" },
  cmd = { "ConformInfo" },
  keys = {
    {
      "<leader>cf",
      function()
        require("conform").format({ async = true })
      end,
      mode = "",
      desc = "Format buffer",
    },
  },
  opts = {
    formatters = {
      vite_plus_oxfmt = {
        command = "vp",
        stdin = false,
        args = { "fmt", "$FILENAME", "--write" },
        cwd = function(_, ctx)
          return vite_plus_root(ctx.buf)
        end,
        require_cwd = true,
      },
      oxfmt = {
        command = "oxfmt",
        stdin = false,
        args = { "$FILENAME" },
      },
    },
    formatters_by_ft = {
      c = { "clang-format" },
      java = { "google-java-format" },
      lua = { "stylua" },
      python = { "black" },
      html = frontend_formatter,
      javascript = frontend_formatter,
      typescript = frontend_formatter,
      javascriptreact = frontend_formatter,
      typescriptreact = frontend_formatter,
      vue = frontend_formatter,
      beancount = { "bean-format" },
      sh = { "shfmt" },
      zsh = { "shfmt" },
      bash = { "shfmt" },
      json = frontend_formatter,
      jsonc = frontend_formatter,
      json5 = frontend_formatter,
      markdown = { "prettier", stop_after_first = true },
    },
    default_format_opts = {
      lsp_format = "fallback",
    },
    format_on_save = function()
      local auto_format_ft = {
        json = true,
        json5 = true,
        jsonc = true,
      }
      local current_ft = vim.bo.filetype
      if auto_format_ft[current_ft] then
        return {
          timeout_ms = 500,
        }
      else
        return false
      end
    end,
  },
}

local lazydev = {
  "folke/lazydev.nvim",
  ft = "lua", -- only load on lua files
  opts = {
    library = {
      -- See the configuration section for more details
      -- Load luvit types when the `vim.uv` word is found
      { path = "${3rd}/luv/library", words = { "vim%.uv" } },
    },
  },
}

local mason = {
  "williamboman/mason.nvim",
  cond = vim.env.NVIM_NO_LSP ~= "1",
  opts = {
    ui = {
      border = "double",
    },
  },
}

local mason_lspconfig = {
  "williamboman/mason-lspconfig.nvim",
  cond = vim.env.NVIM_NO_LSP ~= "1",
  opts = {
    -- 这里的包名应该是 mason 后边的名字，而非主名称
    ensure_installed = {
      "lua_ls",
      "rust_analyzer",
      "clangd",
      "cssls",
      "jsonls", -- json, jsonc, json5, typescript, javascript
      "yamlls",
      "html",
      "emmet_language_server",
      "vue_ls",
      "vimls",
      "bashls",
      "vtsls",
      "pyright",
      "beancount",
      "tailwindcss",
      "eslint",
    },
  },
}

local lspconfig = {
  "neovim/nvim-lspconfig",
  cond = vim.env.NVIM_NO_LSP ~= "1",
  config = function()
    local vue_language_server_path = ""
    local mason_registry_ok, mason_registry = pcall(require, "mason-registry")
    if mason_registry_ok then
      local ok, vue_language_server_pkg = pcall(mason_registry.get_package, mason_registry, "vue-language-server")
      if ok then
        vue_language_server_path = vue_language_server_pkg:get_install_path() .. "/node_modules/@vue/language-server"
      end
    end
    if vue_language_server_path == "" then
      vue_language_server_path = vim.fn.expand("$MASON/packages/vue-language-server/node_modules/@vue/language-server")
    end
    local vue_plugin = {
      name = "@vue/typescript-plugin",
      location = vue_language_server_path,
      languages = { "vue" },
      configNamespace = "typescript",
      enableForWorkspaceTypeScriptDiagnostics = true,
    }
    local vtsls_config = {
      -- 优先取最近的 tsconfig.json 所在目录，避免子包里的 lockfile/package.json 抢走根目录
      root_dir = function(bufnr, on_dir)
        on_dir(
          vim.fs.root(bufnr, { "tsconfig.json", "jsconfig.json" })
            or vim.fs.root(bufnr, { "package-lock.json", "pnpm-lock.yaml", "yarn.lock", "bun.lock", "package.json", ".git" })
        )
      end,
      settings = {
        vtsls = {
          autoUseWorkspaceTsdk = true,
          tsserver = {
            globalPlugins = { vue_plugin },
          },
        },
      },
      init_options = {
        plugins = { vue_plugin },
      },
      filetypes = { "typescript", "javascript", "javascriptreact", "typescriptreact", "vue" },
    }
    local vue_ls_config = {}
    vim.lsp.config("vtsls", vtsls_config)
    vim.lsp.config("vue_ls", vue_ls_config)
    vim.lsp.enable({ "vtsls", "vue_ls" })

    vim.lsp.config("bashls", {
      filetypes = { "bash", "csh", "ksh", "sh", "zsh" },
    })
    local schemastore = require("schemastore")
    vim.lsp.config("jsonls", {
      settings = {
        json = {
          schemas = schemastore.json.schemas(),
          validate = { enable = true },
        },
      },
    })
    local yaml_schema_opts = {}
    local json_patch = schemastore.json.get("JSONPatch")
    if json_patch and type(json_patch.fileMatch) == "table" then
      json_patch = vim.deepcopy(json_patch)
      -- 排除 DSH / Cordis 的 overlay patch 配置，避免被误判为 RFC 6902 JSON Patch
      vim.list_extend(json_patch.fileMatch, {
        "!cordis.patch.yml",
        "!*.cordis.patch.yml",
        "!cordis.patch.yaml",
        "!*.cordis.patch.yaml",
      })
      yaml_schema_opts.replace = { JSONPatch = json_patch }
    end
    vim.lsp.config("yamlls", {
      settings = {
        yaml = {
          schemaStore = {
            -- 禁用内置 SchemaStore，改由 schemastore.nvim 统一管理
            enable = false,
            url = "",
          },
          schemas = schemastore.yaml.schemas(yaml_schema_opts),
        },
      },
    })
    vim.lsp.config("beancount", {
      init_options = {
        journal_file = "~/Nextcloud/beancount/src/main.beancount",
      },
    })
  end,
}

local lsp_signature = {
  "ray-x/lsp_signature.nvim",
  cond = signature == "lsp_signature" and vim.env.NVIM_NO_LSP ~= "1",
  event = { "InsertEnter", "CmdlineEnter" },
  opts = {
    hint_enable = false,
    toggle_key = "<C-y>",
  },
}

local schema_store = { "b0o/schemastore.nvim", ft = { "json", "json5", "jsonc", "yaml" } }

return {
  mason,
  mason_lspconfig,
  conform,
  lazydev,
  lspconfig,
  lsp_signature,
  schema_store,
}
