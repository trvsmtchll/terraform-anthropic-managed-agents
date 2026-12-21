locals {
  # Permission presets for the built-in toolset.
  presets = {
    supervised = { default = "always_ask", bash = "always_ask", mutate = "always_ask", web = "always_allow" }
    balanced   = { default = "always_allow", bash = "auto", mutate = "auto", web = "always_allow" }
    autonomous = { default = "always_allow", bash = "always_allow", mutate = "always_allow", web = "always_allow" }
  }
  p = local.presets[var.permission_preset]

  builtin_configs = [
    { read = { permission_policy = "always_allow" } },
    { grep = { permission_policy = "always_allow" } },
    { glob = { permission_policy = "always_allow" } },
    { bash = { permission_policy = local.p.bash } },
    { edit = { permission_policy = local.p.mutate } },
    { write = { permission_policy = local.p.mutate } },
    {
      web_search = {
        enabled           = var.web_search.enabled
        permission_policy = local.p.web
        allowed_domains   = var.web_search.allowed_domains
      }
    },
    {
      web_fetch = {
        enabled            = var.web_fetch.enabled
        permission_policy  = local.p.web
        allowed_domains    = var.web_fetch.allowed_domains
        max_content_tokens = var.web_fetch.max_content_tokens
      }
    },
  ]

  # Every MCP server must be referenced by an mcp_toolset, so build both halves
  # from the same map.
  mcp_toolsets = [
    for name, server in var.mcp_servers : {
      agent_toolset_20260401 = null
      custom                 = null
      mcp_toolset = {
        mcp_server_name = name
        default_config  = { permission_policy = server.default_policy }
        configs = length(server.always_allow) > 0 ? [
          for tool in server.always_allow : { name = tool, permission_policy = "always_allow" }
        ] : null
      }
    }
  ]

  custom_tools = [
    for tool in var.custom_tools : {
      agent_toolset_20260401 = null
      mcp_toolset            = null
      custom = {
        name         = tool.name
        description  = tool.description
        input_schema = tool.input_schema
      }
    }
  ]

  tools = concat(
    [
      {
        mcp_toolset = null
        custom      = null
        agent_toolset_20260401 = {
          default_config = { permission_policy = local.p.default }
          configs        = local.builtin_configs
        }
      }
    ],
    local.mcp_toolsets,
    local.custom_tools,
  )
}

resource "anthropic_beta_agent" "this" {
  name        = var.name
  description = var.description
  system      = var.system_prompt

  model = {
    id     = var.model_id
    effort = var.effort
  }

  mcp_servers = length(var.mcp_servers) > 0 ? [
    for name, server in var.mcp_servers : { url = { name = name, url = server.url } }
  ] : null

  tools = local.tools

  skills = length(var.skills) > 0 ? [
    for s in var.skills : {
      custom    = s.custom_skill_id != null ? { skill_id = s.custom_skill_id, version = s.version } : null
      anthropic = s.anthropic_skill_id != null ? { skill_id = s.anthropic_skill_id, version = s.version } : null
    }
  ] : null

  multiagent = var.workflows_enabled ? {
    multiagent_20261001 = { workflows = { enabled = {} } }
  } : null

  metadata            = length(var.metadata) > 0 ? var.metadata : null
  deletion_protection = var.deletion_protection
}
