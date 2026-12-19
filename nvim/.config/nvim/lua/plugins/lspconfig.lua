-- ============================================================================
-- PLUGIN DECLARATIONS
-- ============================================================================
-- Install core LSP, tool management, completion, linting, and fuzzy-finding
-- dependencies using Neovim's built-in package manager. Note that rustaceanvim
-- manages rust-analyzer independently and should not be registered in lspconfig.
vim.pack.add({
	"https://github.com/neovim/nvim-lspconfig",
	"https://github.com/mason-org/mason.nvim",
	"https://github.com/mason-org/mason-lspconfig.nvim",
	"https://github.com/WhoIsSethDaniel/mason-tool-installer.nvim",
	"https://github.com/creativenull/efmls-configs-nvim",
	{
		src = "https://github.com/saghen/blink.cmp",
		version = "v1.10.2", -- Pin to the v1.x release series for API stability
	},
	"https://github.com/L3MON4D3/LuaSnip", -- Snippet engine required by blink.cmp
	"https://github.com/mrcjkb/rustaceanvim", -- Standalone Rust LSP and tooling integration
	"https://github.com/ibhagwan/fzf-lua",
})

-- ============================================================================
-- MASON, LANGUAGE SERVERS & EXTERNAL TOOL INSTALLATION
-- ============================================================================
require("mason").setup({})

-- Automatically install all configured language servers and EFM
require("mason-lspconfig").setup({
	ensure_installed = {
		"lua_ls",
		"pyright",
		"bashls",
		"ts_ls",
		"gopls",
		"clangd",
		"efm",
		"dockerls",
		"texlab",
	},
})

-- Automatically install all external linters and formatters referenced by EFM.
-- Package names here match the Mason registry (e.g., "revive" for go_revive).
require("mason-tool-installer").setup({
	ensure_installed = {
		-- C / C++
		"clang-format",
		"cpplint",
		-- Go
		"gofumpt",
		"revive",
		-- Lua
		"stylua",
		"luacheck",
		-- Python
		"black",
		"flake8",
		-- Shell / Bash
		"shfmt",
		"shellcheck",
		-- LaTeX
		"latexindent",
		-- Web / JSON / Markdown
		"prettierd",
		"eslint_d",
		"fixjson",
	},
	run_on_start = true,
})

-- ============================================================================
-- DIAGNOSTICS & FLOATING WINDOW APPEARANCE
-- ============================================================================
local diagnostic_signs = {
	Error = " ",
	Warn = " ",
	Hint = "  ",
	Info = " ",
}

vim.diagnostic.config({
	virtual_text = {
		prefix = "●",
		spacing = 4,
	},
	signs = {
		text = {
			[vim.diagnostic.severity.ERROR] = diagnostic_signs.Error,
			[vim.diagnostic.severity.WARN] = diagnostic_signs.Warn,
			[vim.diagnostic.severity.INFO] = diagnostic_signs.Info,
			[vim.diagnostic.severity.HINT] = diagnostic_signs.Hint,
		},
	},
	underline = true,
	update_in_insert = false,
	severity_sort = true,
	float = {
		border = "rounded",
		source = true,
		header = "",
		prefix = "",
		focusable = false,
		style = "minimal",
	},
})

-- Apply rounded borders globally across all native floating windows
vim.o.winborder = "rounded"

-- ============================================================================
-- LSP KEYBINDINGS & BUFFER ATTACHMENT
-- ============================================================================
-- Dedicated augroup to prevent duplicate autocommands when reloading configuration
local lsp_group = vim.api.nvim_create_augroup("UserLspConfig", { clear = true })

--- Configures buffer-local keymaps whenever a language server attaches.
---@param ev table Autocommand event payload containing buffer and client metadata.
local function lsp_on_attach(ev)
	local client = vim.lsp.get_client_by_id(ev.data.client_id)
	if not client then
		return
	end

	local bufnr = ev.buf
	local opts = { noremap = true, silent = true, buffer = bufnr }

	-- Navigation and symbol lookup
	vim.keymap.set("n", "<leader>gd", function()
		require("fzf-lua").lsp_definitions({ jump_to_single_result = true })
	end, opts)
	vim.keymap.set("n", "<leader>gD", vim.lsp.buf.definition, opts)
	vim.keymap.set("n", "<leader>gS", function()
		vim.cmd("vsplit")
		vim.lsp.buf.definition()
	end, opts)
	vim.keymap.set("n", "<leader>fr", function()
		require("fzf-lua").lsp_references()
	end, opts)
	vim.keymap.set("n", "<leader>ft", function()
		require("fzf-lua").lsp_typedefs()
	end, opts)
	vim.keymap.set("n", "<leader>fs", function()
		require("fzf-lua").lsp_document_symbols()
	end, opts)
	vim.keymap.set("n", "<leader>fw", function()
		require("fzf-lua").lsp_workspace_symbols()
	end, opts)
	vim.keymap.set("n", "<leader>fi", function()
		require("fzf-lua").lsp_implementations()
	end, opts)

	-- Documentation, refactoring, and diagnostics
	vim.keymap.set("n", "K", vim.lsp.buf.hover, opts)
	vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, opts)
	vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, opts)
	vim.keymap.set("n", "<leader>D", function()
		vim.diagnostic.open_float({ scope = "line" })
	end, opts)

	-- Organize imports and trigger formatting if supported by the attached server
	if client:supports_method("textDocument/codeAction", bufnr) then
		vim.keymap.set("n", "<leader>oi", function()
			vim.lsp.buf.code_action({
				context = { only = { "source.organizeImports" }, diagnostics = {} },
				apply = true,
				bufnr = bufnr,
			})
			vim.defer_fn(function()
				vim.lsp.buf.format({ bufnr = bufnr })
			end, 50)
		end, opts)
	end
end

vim.api.nvim_create_autocmd("LspAttach", {
	group = lsp_group,
	callback = lsp_on_attach,
})

vim.keymap.set("n", "<leader>q", function()
	vim.diagnostic.setloclist({ open = true })
end, { desc = "Open diagnostic location list" })

-- ============================================================================
-- AUTOCOMPLETION, LIVE SIGNATURES & CLIENT CAPABILITIES
-- ============================================================================
-- Initialize blink.cmp synchronously before enabling language servers so that
-- extended LSP capabilities are advertised immediately when opening files.
local blink = require("blink.cmp")
blink.setup({
	keymap = {
		preset = "none",
		["<C-Space>"] = { "show", "show_documentation", "hide_documentation" },
		["<CR>"] = { "accept", "fallback" },
		["<C-n>"] = { "select_next", "fallback" },
		["<C-p>"] = { "select_prev", "fallback" },
		["<C-u>"] = { "scroll_documentation_up", "fallback" },
		["<C-d>"] = { "scroll_documentation_down", "fallback" },
		["<Tab>"] = { "snippet_forward", "fallback" },
		["<S-Tab>"] = { "snippet_backward", "fallback" },
	},
	appearance = {
		nerd_font_variant = "mono",
	},
	completion = {
		menu = {
			-- Automatically suggest functions, methods, and variables as you type,
			-- while keeping Markdown prose buffers distraction-free.
			auto_show = function()
				return vim.bo.filetype ~= "markdown"
			end,
			draw = {
				treesitter = { "lsp" }, -- Syntax-highlight completion items
			},
		},
		documentation = {
			auto_show = true,
			auto_show_delay_ms = 200, -- Show function signatures and docstrings automatically
		},
		ghost_text = {
			enabled = true, -- Preview the top suggestion inline as you type
		},
	},
	signature = {
		enabled = true, -- Display parameter hints while typing inside function calls
	},
	sources = {
		default = { "lsp", "path", "buffer", "snippets" },
	},
	snippets = {
		expand = function(snippet)
			require("luasnip").lsp_expand(snippet)
		end,
	},
	fuzzy = {
		implementation = "prefer_rust",
		prebuilt_binaries = { download = true },
	},
})

local capabilities = blink.get_lsp_capabilities()

-- Broadcast completion capabilities to all native LSPs and to rustaceanvim
vim.lsp.config("*", { capabilities = capabilities })
vim.g.rustaceanvim = {
	server = {
		capabilities = capabilities,
	},
}

-- ============================================================================
-- LANGUAGE SERVER DEFINITIONS
-- ============================================================================
vim.lsp.config("lua_ls", {
	settings = {
		Lua = {
			diagnostics = { globals = { "vim" } },
			telemetry = { enable = false },
		},
	},
})

vim.lsp.config("pyright", {})
vim.lsp.config("bashls", {})
vim.lsp.config("ts_ls", {})
vim.lsp.config("gopls", {})
vim.lsp.config("clangd", {}) -- Requires compile_commands.json for multi-file C/C++ projects
vim.lsp.config("dockerls", {})
vim.lsp.config("texlab", {})

-- ============================================================================
-- EXTERNAL LINTERS & FORMATTERS (EFM)
-- ============================================================================
-- Route all external linting and formatting through efm-langserver to keep
-- formatting behavior consistent and avoid conflicts with native LSPs.
local luacheck = require("efmls-configs.linters.luacheck")
local stylua = require("efmls-configs.formatters.stylua")
local flake8 = require("efmls-configs.linters.flake8")
local black = require("efmls-configs.formatters.black")
local prettier_d = require("efmls-configs.formatters.prettier_d")
local eslint_d = require("efmls-configs.linters.eslint_d")
local fixjson = require("efmls-configs.formatters.fixjson")
local shellcheck = require("efmls-configs.linters.shellcheck")
local shfmt = require("efmls-configs.formatters.shfmt")
local cpplint = require("efmls-configs.linters.cpplint")
local clangfmt = require("efmls-configs.formatters.clang_format")
local go_revive = require("efmls-configs.linters.go_revive")
local gofumpt = require("efmls-configs.formatters.gofumpt")
local latexindent = require("efmls-configs.formatters.latexindent")

vim.lsp.config("efm", {
	filetypes = {
		"c",
		"cpp",
		"css",
		"scss",
		"go",
		"html",
		"javascript",
		"javascriptreact",
		"json",
		"jsonc",
		"lua",
		"markdown",
		"python",
		"sh",
		"typescript",
		"typescriptreact",
		"vue",
		"svelte",
		"tex",
		"latex",
	},
	init_options = {
		documentFormatting = true,
		documentFormattingProvider = true,
	},
	on_init = function(client)
		client.server_capabilities.documentFormattingProvider = true
		client.server_capabilities.documentRangeFormattingProvider = true
	end,
	settings = {
		languages = {
			c = { clangfmt, cpplint },
			cpp = { clangfmt, cpplint },
			go = { gofumpt, go_revive },
			lua = { luacheck, stylua },
			python = { flake8, black },
			sh = { shellcheck, shfmt },
			tex = { latexindent },
			latex = { latexindent },
			css = { prettier_d },
			scss = { prettier_d },
			html = { prettier_d },
			markdown = { prettier_d },
			json = { eslint_d, fixjson },
			jsonc = { eslint_d, fixjson },
			javascript = { eslint_d, prettier_d },
			javascriptreact = { eslint_d, prettier_d },
			typescript = { eslint_d, prettier_d },
			typescriptreact = { eslint_d, prettier_d },
			vue = { eslint_d, prettier_d },
			svelte = { eslint_d, prettier_d },
		},
	},
})

-- Activate all configured language servers
vim.lsp.enable({
	"lua_ls",
	"pyright",
	"bashls",
	"ts_ls",
	"gopls",
	"clangd",
	"dockerls",
	"texlab",
	"efm",
})

-- ============================================================================
-- FORMAT ON SAVE
-- ============================================================================
-- Automatically format supported source files prior to writing to disk.
-- Prefers EFM when attached, and falls back to rust-analyzer for Rust buffers.
vim.api.nvim_create_autocmd("BufWritePre", {
	group = lsp_group,
	pattern = {
		"*.lua",
		"*.py",
		"*.rs",
		"*.go",
		"*.js",
		"*.jsx",
		"*.ts",
		"*.tsx",
		"*.json",
		"*.css",
		"*.scss",
		"*.html",
		"*.sh",
		"*.bash",
		"*.zsh",
		"*.c",
		"*.cpp",
		"*.h",
		"*.hpp",
		"*.tex",
		"*.bib",
	},
	callback = function(args)
		-- Skip non-standard scratch, help, or unmodifiable buffers
		if vim.bo[args.buf].buftype ~= "" or not vim.bo[args.buf].modifiable then
			return
		end

		local efm_active = false
		for _, client in ipairs(vim.lsp.get_clients({ bufnr = args.buf })) do
			if client.name == "efm" then
				efm_active = true
				break
			end
		end

		if efm_active then
			vim.lsp.buf.format({
				bufnr = args.buf,
				timeout_ms = 2000,
				name = "efm",
			})
		elseif vim.bo[args.buf].filetype == "rust" then
			vim.lsp.buf.format({
				bufnr = args.buf,
				timeout_ms = 2000,
				name = "rust-analyzer",
			})
		end
	end,
})
