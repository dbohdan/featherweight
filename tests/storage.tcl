#! /usr/bin/env tclsh
# Tests for the split state: featherweight/config.tcl for the configuration
# and one file per session under featherweight/sessions/.

source [file join [file dirname [info script]] lib.tcl]
test::start

set config_path [::featherweight::config_path]
set state_path [::featherweight::state_path]
set sessions_dir [::featherweight::sessions_dir]
# A state file left by an earlier run would stand in for choices this run
# never made.
file delete -force $state_path

puts "== fresh start =="
::featherweight::init_config
ok "the state directories exist" {
    expr {[file isdirectory $sessions_dir]}
}
ok "no state file was written: loading is not a choice" {
    expr {![file exists $state_path]}
}
ok "no config file was created: the harness only reads one" {
    expr {![file exists $config_path]}
}
ok "the defaults are the configuration" {
    expr {[::featherweight::load_config] eq {}}
}
ok "the defaults are 5 retries, 300 seconds, a 10 point font, and free routing" {
    set c $::featherweight::config
    expr {[dict get $c retries] == 5
        && [dict get $c timeout] == 300
        && [dict get $c font_size] == 10
        && [dict get $c provider_order] eq {}
        && [dict get $c provider_ignore] eq {}
        && [dict get $c provider_fallbacks] eq {true}}
}
ok "without a config the key comes from OPENROUTER_API_KEY" {
    set code [catch {::featherweight::api_key} key]
    if {[info exists ::env(OPENROUTER_API_KEY)]} {
        expr {$code == 0 && $key eq $::env(OPENROUTER_API_KEY)}
    } else {
        # Neither the config nor the environment has it: refused by
        # name rather than sent empty.
        expr {$code == 1}
    }
}
set had_key [info exists ::env(OPENROUTER_API_KEY)]
if {$had_key} {
    set saved_key $::env(OPENROUTER_API_KEY)
    unset ::env(OPENROUTER_API_KEY)
}
set code [catch {::featherweight::api_key} message]
if {$had_key} {
    set ::env(OPENROUTER_API_KEY) $saved_key
}
ok "a missing key is named, not sent empty" {
    expr {$code == 1
        && [string first {OPENROUTER_API_KEY} $message] >= 0}
}
dict set ::featherweight::config api_key {   }
set had_blank_key [info exists ::env(OPENROUTER_API_KEY)]
if {$had_blank_key} {
    set saved_blank_key $::env(OPENROUTER_API_KEY)
    unset ::env(OPENROUTER_API_KEY)
}
set code [catch {::featherweight::api_key} message]
if {$had_blank_key} {
    set ::env(OPENROUTER_API_KEY) $saved_blank_key
}
dict set ::featherweight::config api_key {}
ok "a blank key is a missing key, not a key" {
    expr {$code == 1
        && [string first {OPENROUTER_API_KEY} $message] >= 0}
}
ok "default session holds the system message" {
    set messages [::featherweight::load_session default]
    expr {[llength $messages] == 1
        && [dict get [lindex $messages 0] role] eq {system}}
}
ok "only the current session was read into memory" {
    expr {[dict keys $::featherweight::sessions] eq {default}}
}
ok "the timestamp format is the one used for display" {
    expr {[::featherweight::format_time 1794401724]
        eq [clock format 1794401724 -format {%Y-%m-%d %H:%M:%S %z}]}
}

# Write a config file as a user would: plain Tcl with set lines.
proc write_config {lines} {
    set path [::featherweight::config_path]
    ::fileutil::writeFile -encoding utf-8 $path $lines
    return $path
}

# Write the state file as save_state would: one [list state key value] per
# line. Saving and deleting it by hand is how a user resets it.
proc write_state {lines} {
    set path [::featherweight::state_path]
    ::fileutil::writeFile -encoding utf-8 $path $lines
    return $path
}
proc clear_state {} {
    file delete -force [::featherweight::state_path]
}

puts "== a config.tcl is read =="
write_config {
    set retries 2
    set provider_order {tenstorrent}
    set api_key $::env(TEST_API_KEY)
}
set ::env(TEST_API_KEY) test-key
set before [::featherweight::load_config]
ok "the file's settings are read, in their own types" {
    expr {[dict get $before retries] eq {2}
        && [dict get $before provider_order] eq {tenstorrent}
        && [dict get $before api_key] eq {test-key}
        && [llength [dict keys $before]] == 3}
}
::featherweight::init_config
ok "init_config merges them over the defaults" {
    set c $::featherweight::config
    expr {[dict get $c retries] == 2
        && [dict get $c provider_order] eq {tenstorrent}
        && [dict get $c api_key] eq {test-key}
        && [dict get $c model] eq {xiaomi/mimo-v2.6-flash}}
}
ok "the system prompt still seeds the empty default session" {
    set messages [::featherweight::load_session default]
    expr {[llength $messages] == 1}
}

puts "== the config file is never written =="
set bytes [slurp $config_path]
::featherweight::append_message [dict create role user content {hello}]
::featherweight::switch_session other
ok "sessions and switches leave the file byte-identical" {
    expr {[slurp $config_path] eq $bytes}
}
::featherweight::switch_session default

puts "== a refused setting is refused by name =="
write_config {
    set retries 5
    set retry 3
}
fails "an unknown setting is refused" {::featherweight::load_config}
ok "the error names it" {
    set ::featherweight::loaded {}
    catch {::featherweight::load_config} ::featherweight::loaded
    expr {[string first {unknown setting "retry"} $::featherweight::loaded] >= 0}
}
ok "the error names the file" {
    expr {[string first $config_path $::featherweight::loaded] >= 0}
}

write_config {set model stale-model}
fails "a state setting is refused" {::featherweight::load_config}
ok "the refusal names the setting and the slash command that sets it" {
    set ::featherweight::loaded {}
    catch {::featherweight::load_config} ::featherweight::loaded
    expr {[string first {model is not a config setting} $::featherweight::loaded] >= 0
        && [string first {/model} $::featherweight::loaded] >= 0}
}

puts "== a value's shape is refused =="
write_config {set retries -1}
fails "a negative retry count is refused" {::featherweight::init_config}
write_config {set timeout 0}
fails "a zero timeout is refused" {::featherweight::init_config}
write_config {set font_size 3}
fails "a font size too small to read is refused" {::featherweight::init_config}
write_config [list set extra_headers \{]
fails "a header list that is not a list is refused" {::featherweight::init_config}
write_config [list set provider_order \{]
fails "a provider list that is not a list is refused" {
    # a bare word is a string, not a list, but llength would accept it --
    # the real refusal is a value that cannot be a list at all
    ::featherweight::init_config
}
write_config {set provider_fallbacks maybe}
fails "provider_fallbacks must be true or false" {::featherweight::init_config}
write_config {set endpoint https://openrouter.ai/v1/chat/completions}
fails "the site path is refused as an endpoint" {::featherweight::init_config}
ok "the refusal names the API path to use" {
    set ::featherweight::loaded {}
    catch {::featherweight::init_config} ::featherweight::loaded
    expr {[string first {https://openrouter.ai/api/v1/chat/completions} $::featherweight::loaded] >= 0}
}
write_config {set endpoint https://example.test/api/v1/}
fails "an endpoint with a trailing slash is refused" {::featherweight::init_config}
write_config {}

puts "== provider lists compose, one slug cannot be both =="
write_config {
    set provider_order {cohere}
    set provider_ignore {xiaomi}
}
ok "a preference and an exclusion may both be set" {
    expr {![catch {::featherweight::init_config}]
        && [dict get $::featherweight::config provider_order] eq {cohere}
        && [dict get $::featherweight::config provider_ignore] eq {xiaomi}}
}
write_config {
    set provider_order {cohere}
    set provider_ignore {cohere}
}
fails "one provider cannot be both allowed and ignored" {::featherweight::init_config}

puts "== a missing env var is said plainly =="
write_config {set api_key $::env(NO_SUCH_KEY_FOR_TEST)}
fails "a config that reads an unset variable is refused" {::featherweight::load_config}
ok "the message says which variable, not its value" {
    catch {::featherweight::load_config} ::featherweight::loaded
    expr {[string first {$::env(NO_SUCH_KEY_FOR_TEST)} $::featherweight::loaded] >= 0}
}

puts "== blocked commands are refused =="
write_config {exit}
fails "exit does not end the load" {::featherweight::load_config}
write_config {package require http}
fails "package is not available" {::featherweight::load_config}
write_config {exec ls}
fails "exec is not available" {::featherweight::load_config}
write_config {open /etc/passwd}
fails "opening a file is not available" {::featherweight::load_config}

puts "== a bad state starts over =="
write_config ""
write_state {state current_session {bad/name}}
set ::featherweight::sessions [dict create]
::featherweight::init_config
ok "it falls back to the default session" {
    expr {[dict get $::featherweight::config current_session] eq {default}}
}

puts "== an empty session file is seeded =="
set empty_session [file join $sessions_dir empty1]
::fileutil::writeFile -encoding utf-8 $empty_session {}
write_state {state current_session empty1}
set ::featherweight::sessions [dict create]
::featherweight::init_config
ok "the system message is written into it" {
    set messages [::featherweight::current_messages]
    expr {[llength $messages] == 1
        && [dict get [lindex $messages 0] role] eq {system}
        && [file size $empty_session] > 0}
}
file delete -force $empty_session
clear_state

puts "== the state file is read =="
write_state {
state model state-model
state context_size 4096
state current_session default
}
set ::featherweight::sessions [dict create]
::featherweight::init_config
ok "its three settings are read, in their own types" {
    set c $::featherweight::config
    expr {[dict get $c model] eq {state-model}
        && [dict get $c context_size] == 4096
        && [dict get $c current_session] eq {default}}
}

puts "== a slash command saves its choice, and only its =="
write_state {state model slash-model}
::featherweight::handle_slash_command {/model slash-model}
ok "/model writes the state file" {
    expr {[dict get [::featherweight::load_state] model] eq {slash-model}}
}
dict set ::featherweight::config model run-only-model
::featherweight::handle_slash_command {/session default}
ok "another command's save does not leak a run-only model into state" {
    expr {[dict get [::featherweight::load_state] model] eq {slash-model}}
}
::featherweight::handle_slash_command {/context-size 8192}
ok "/context-size writes the state file" {
    expr {[dict get [::featherweight::load_state] context_size] eq {8192}}
}
ok "the config file is still untouched" {
    expr {[slurp $config_path] eq ""}
}
::featherweight::switch_session other
ok "switch_session writes nothing: -s and replay share it" {
    expr {[dict get [::featherweight::load_state] current_session] ne {other}}
}
::featherweight::startup_configure [dict create model m-run-only]
ok "-m's choice is not written to state" {
    expr {[dict get [::featherweight::load_state] model] eq {slash-model}}
}
::featherweight::startup_configure [dict create]
set ::featherweight::startup_overrides [dict create]

puts "== state sits over the defaults =="
write_config ""
write_state {state model state-model}
set ::featherweight::sessions [dict create]
::featherweight::init_config
ok "for the three, state overrides the default" {
    expr {[dict get $::featherweight::config model] eq {state-model}}
}

puts "== a corrupt state is discarded, an unknown key refused =="
write_state {this line is not a state line}
set ::featherweight::sessions [dict create]
::featherweight::init_config
ok "a line that is not state is dropped, not fatal" {
    expr {[dict get $::featherweight::config model] eq {xiaomi/mimo-v2.6-flash}}
}
write_state {state retry 3}
fails "an unknown state key is refused by the reader" {::featherweight::load_state}
set ::featherweight::sessions [dict create]
::featherweight::init_config
ok "and the run carries on with the defaults" {
    expr {[dict get $::featherweight::config model] eq {xiaomi/mimo-v2.6-flash}}
}
write_state {state context_size 10}
set ::featherweight::sessions [dict create]
::featherweight::init_config
ok "a context_size state cannot make sense of is dropped" {
    expr {[dict get $::featherweight::config context_size] == 1048576}
}

puts "== session check sees the state =="
write_state {state model check-model}
ok "a state the reader accepts passes the check" {
    expr {[::featherweight::session_check] == 0}
}
write_state {state retry 3}
ok "a state the reader refuses is reported" {
    expr {[::featherweight::session_check] == 1}
}
clear_state

puts "== the legacy files are ignored =="
set legacy [file join $::test::work featherweight.conf]
::fileutil::writeFile -encoding utf-8 $legacy "debug true\n"
set old [file join [::featherweight::state_dir] config]
::fileutil::writeFile -encoding utf-8 $old "debug true\nmodel stale\n"
set ::featherweight::sessions [dict create]
::featherweight::init_config
ok "neither the old featherweight.conf nor the old dict config is read" {
    expr {[slurp $legacy] eq "debug true\n"
        && [slurp $old] eq "debug true\nmodel stale\n"
        && [dict get $::featherweight::config model] ne {stale}}
}
file delete -force $legacy $old
write_config ""

puts "== compaction writes to the session file =="
dict set ::featherweight::config context_size 4096
set messages [list [dict create role system content {system prompt}]]
for {set turn 0} {$turn < 6} {incr turn} {
    lappend messages [dict create role user content [string repeat "user $turn " 200]]
    lappend messages [dict create role assistant content [string repeat "reply $turn " 200]]
}
::featherweight::set_current_messages $messages
set before_count [llength $messages]
set before_tokens [::featherweight::messages_tokens $messages]
ok "compaction runs and folds the history" {
    expr {$before_tokens > [::featherweight::history_budget]
        && [::featherweight::compact_context] == 1}
}
set folded [::featherweight::current_messages]
set ::featherweight::sessions [dict create]
set reloaded [::featherweight::current_messages]
ok "the folded history is what is on disk" {
    expr {[llength $folded] < $before_count
        && [llength $folded] >= 3
        && [dict get [lindex $folded 0] role] eq {system}
        && [dict get [lindex $folded 1] role] eq {user}
        && [string first {[featherweight]} [dict get [lindex $folded 1] content]] == 0
        && [dict get [lindex $folded 2] role] eq {user}
        && [lrange $reloaded 0 end] eq [lrange $folded 0 end]}
}

puts "== a long conversation does not bloat the state =="
for {set i 0} {$i < 60} {incr i} {
    ::featherweight::append_message [dict create \
        role user \
        content [string repeat "abcdefghij" 200]]
}
ok "the config file is not touched" {
    expr {[slurp $config_path] eq "" && ![file exists $state_path]}
}
ok "the session file holds every message" {
    set ::featherweight::sessions [dict create]
    set messages [::featherweight::current_messages]
    expr {[llength $messages] >= 60
        && [file size [file join $sessions_dir [::featherweight::current_session_name]]] > 100000}
}

puts "== attached images =="
# A PNG header with real dimensions is all the estimator reads.
set png [file join $::test::work shot.png]
::fileutil::writeFile -encoding binary $png [string cat "\x89PNG\r\n\x1a\n" \
    [binary format I 13] IHDR [binary format II 888 655] {fake image bytes}]
set parts [list \
    [dict create type text text {look at this}] \
    [dict create type image name shot.png path $png] \
]
set message [dict create role user content $parts time [clock seconds]]
set json [::featherweight::json_message $message]
ok "an image becomes a data URL in the request" {
    expr {[string first {image_url} $json] >= 0
        && [string first {base64,} $json] >= 0
        && [string first {look at this} $json] >= 0}
}
ok "an image is estimated from its dimensions, not its bytes" {
    expr {[::featherweight::image_tokens $png] == 765
        && [::featherweight::message_tokens $message]
            == 765 + [::featherweight::estimate_tokens {look at this}]}
}
ok "an image of unknown shape is counted on the high side" {
    expr {[::featherweight::image_tokens [file join $::test::work nope.png]] == 1600}
}
ok "a very large image is capped where the provider downscales" {
    set big [file join $::test::work big.png]
    ::fileutil::writeFile -encoding binary $big [string cat "\x89PNG\r\n\x1a\n" \
        [binary format I 13] IHDR [binary format II 8000 8000] {}]
    expr {[::featherweight::image_tokens $big] == 2600}
}
ok "a message with parts round trips and shows its images" {
    ::featherweight::set_current_messages [list $message]
    set ::featherweight::sessions [dict create]
    set reloaded [::featherweight::current_messages]
    expr {[dict get [lindex $reloaded 0] content] eq $parts
        && [string first {[image: shot.png]} \
            [::featherweight::content_display [dict get [lindex $reloaded 0] content]]] >= 0}
}

puts "== config.example.tcl documents only real settings =="
set example [file join [file dirname $::test::harness] config.example.tcl]
set example_text [slurp $example]
set documented {}
foreach line [split $example_text \n] {
    if {[regexp {^#set (\w+)} $line -> name]} {
        lappend documented $name
    }
}
set unknown {}
foreach name $documented {
    if {![dict exists $::featherweight::default_config $name]} {
        lappend unknown $name
    }
}
ok "every #set in the example names a setting the harness knows" {
    expr {[llength $documented] > 10 && [llength $unknown] == 0}
}
set as_config {}
foreach name $documented {
    if {$name in $::featherweight::state_keys} {
        lappend as_config $name
    }
}
ok "no #set in the example names a state setting" {
    expr {[llength $as_config] == 0}
}
set missing {}
foreach name [dict keys $::featherweight::default_config] {
    if {$name in $::featherweight::state_keys} continue
    if {$name ni $documented} {
        lappend missing $name
    }
}
ok "the example documents every config setting" {
    expr {[llength $missing] == 0}
}
foreach name $missing {
    ::puts stdout "  undocumented: $name"
}
ok "the example's state section names all three and their commands" {
    expr {[string first {/model} $example_text] >= 0
        && [string first {/context-size} $example_text] >= 0
        && [string first {/session} $example_text] >= 0}
}

puts "== every procedure compiles =="
set source [slurp $::test::harness]
ok "the source is complete Tcl" {expr {[info complete $source]}}
set uncompiled {}
foreach name [lsort [info procs ::featherweight::*]] {
    if {[catch {::tcl::unsupported::disassemble proc $name} error]} {
        lappend uncompiled "$name: $error"
    }
}
ok "all procedures compile" {expr {[llength $uncompiled] == 0}}
foreach error $uncompiled {
    ::puts stdout "  $error"
}

test::finish