-- Diagnostic configuration (Neovim 0.12 native)
vim.diagnostic.config({
	virtual_text = true,
	signs = true,
	underline = true,
	update_in_insert = false,
})

-- Detect OpenAPI / Swagger YAML specs by header so plain YAML stays LSP-free
local function detect_yaml_openapi(_, bufnr)
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, 30, false)
	for _, line in ipairs(lines) do
		if line:match("^%s*[\"']?openapi[\"']?%s*:") or line:match("^%s*[\"']?swagger[\"']?%s*:") then
			return "yaml.openapi"
		end
	end
	return "yaml"
end

vim.filetype.add({
	extension = {
		yaml = detect_yaml_openapi,
		yml = detect_yaml_openapi,
	},
})

-- Set completion capabilities globally for all servers
local capabilities = require("cmp_nvim_lsp").default_capabilities()
vim.lsp.config("*", {
	capabilities = capabilities,
})

vim.lsp.config("pyright", {
	settings = {
		python = {
			analysis = {
				typeCheckingMode = "off",
			},
		},
	},
})

local spectral_files = {
	".spectral.yaml",
	".spectral.yml",
	".spectral.json",
	"spectral.yaml",
	"spectral.yml",
	"spectral.json",
}

local function find_spectral_ruleset(root_dir)
	if not root_dir then
		return nil
	end
	local uv = vim.uv or vim.loop
	for _, name in ipairs(spectral_files) do
		local candidate = vim.fs.joinpath(root_dir, name)
		if uv.fs_stat(candidate) then
			return candidate
		end
	end
	return nil
end

vim.lsp.config("speclynx_lsp", {
	cmd = { "speclynx-lsp" },
	filetypes = { "yaml.openapi" },
	root_markers = vim.list_extend(vim.deepcopy(spectral_files), { ".git" }),
	before_init = function(params, config)
		local spectral_rules = find_spectral_ruleset(config.root_dir)
		local openapi_cfg = {
			validation = {
				applyJsonSchemaValidation = true,
				betterErrorsForJsonSchema = true,
				referenceValidation = true,
				semanticLinting = true,
				applySpectralValidation = spectral_rules ~= nil,
				spectralRulesFile = spectral_rules or "",
			},
		}
		params.initializationOptions = { extensionConfig = openapi_cfg }
		config.settings = vim.tbl_deep_extend("force", config.settings or {}, {
			speclynx = { openapi = openapi_cfg },
		})
	end,
})

-- Enable installed servers
local servers = { "lua_ls", "gopls", "pyright", "clojure_lsp", "speclynx_lsp" }
for _, server in ipairs(servers) do
	vim.lsp.enable(server)
end
