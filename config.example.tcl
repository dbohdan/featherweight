# Featherweight's configuration.
#
# Copy this file to the Featherweight directory for the project -- normally
# `featherweight/config.tcl`, next to the sessions directory -- and edit it there.
#
# It is plain Tcl, evaluated once at start in a safe interpreter (without I/O,
# `exec`, and `exit`, with a copy of `::env`). Every setting is one `set`,
# and the name must be one this file documents; any other names are refused.
# Unset your temporary variables, like those left behind by a loop.
#
# Every setting is optional: what you leave out stays default. The
# defaults are also the complete list of legal names -- `default_config` in
# `featherweight.tcl`.
#
# Featherweight doesn't modify your config file.

## The request

# Where requests go.
#set endpoint https://openrouter.ai/api/v1/chat/completions

# The API key. Without this line the key comes from OPENROUTER_API_KEY in
# the environment -- exporting that one variable is enough, with no
# config.tcl at all. Setting it here overrides the environment.
# $::env(NAME) reads an environment variable; the environment is copied into
# the evaluator, so this keeps the key itself out of the file. Read once, at
# start; a variable that is not set is refused then, by name.
#set api_key $::env(OPENROUTER_API_KEY)

# How often a request the network or the server drops is sent again, and how
# long one request may take, in seconds.
#set retries 5
#set timeout 300

# The headers in the curl request, like `x-opencode-session: foo` for
# OpenCode Go.
#set extra_headers {}

## OpenRouter routing

# Prefer these providers for the model, in this order. With
# provider_fallbacks false, one slug pins the request to that provider.
# Slugs come from https://openrouter.ai/api/v1/models/<model>/endpoints
#set provider_order {tenstorrent}

# Use every provider except these. Composes with provider_order.
#set provider_ignore {xiaomi}

# With an order: false keeps the pin even when the ordered providers have
# nothing; true (the default) lets OpenRouter fall back elsewhere.
#set provider_fallbacks false

## The interface and the log

# Baseline font size, in points, for the conversation, the debug log, the
# labels and the input.
#set font_size 10

# Show non-error debug entries when true; errors are shown either way.
# Without a window they append to featherweight-debug.log in the project
# root. The Debug pane itself is not saved.
#set debug true

# How timestamps are formatted in the log and the session listings, as
# clock format expects.
#set timestamp_format {%Y-%m-%d %H:%M:%S %z}

## Timeouts for the tools the model runs, in seconds

# One command may take before it is killed; the model can ask for more or
# less on a single call.
#set exec_timeout 60

# One whole run_code call, code and commands together. The model can extend
# it per call with ::run_code::deadline.
#set run_code_timeout 300

## The conversation

# The message every conversation starts with.
#set system_prompt {
#    You are an expert software developer working with a user on their code.
#    The user will ask for changes to the code, or ask questions about it.
#    If a request is ambiguous, ask clarifying questions before making changes.
#
#    You have tools for reading and editing files, running Tcl code, and
#    learning about this process.
#    Prefer read_file, write_file, and edit_file for file operations.
#    Use run_code for other operations in the user's environment.
#}

## The state

# The model, context size, and session name are not in the config.
# They are saved in `featherweight/state` automatically. Change them with
# the slash commands `/model`, `/context-size` and `/session`; delete the
# file to reset all three.
