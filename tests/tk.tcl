#! /usr/bin/env tclsh
# Tk test: the interface replays and switches sessions from the stored files,
# and /compact refreshes the conversation view.

source [file join [file dirname [info script]] lib.tcl]
test::start
package require Tk

proc check {label condition} {
    if {[catch {uplevel 1 [list expr $condition]} result]} {
        incr ::test::failed
        ::puts stdout "FAIL $label: $result"
        return
    }
    if {$result} {
        incr ::test::passed
        ::puts stdout "pass  $label"
    } else {
        incr ::test::failed
        ::puts stdout "FAIL $label"
    }
}

# The current value of one option of a text tag. Tk 8.6 hands back a record of
# five fields -- the option name, three empty ones, then the value -- so take
# the value from wherever it turns up rather than assuming a shape.
::featherweight::init_config
if {[catch {::featherweight::build_ui} error]} {
    ::puts stdout "FAIL build_ui: $error"
    exit 1
}
::puts stdout "pass  build_ui"
incr ::test::passed

# Geometry is only real once Tk has laid the window out; build_ui no longer
# takes an update of its own.
update

check "the title is set when the window is built" \
    {[wm title .] eq "Featherweight - [file tail [pwd]]/ - [dict get $::featherweight::config model]"}

set chat [dict get $::featherweight::W chat]

::featherweight::switch_session foldme
for {set i 0} {$i < 6} {incr i} {
    ::featherweight::append_message [dict create \
        role user \
        content "user $i"]
    ::featherweight::append_message [dict create \
        role assistant \
        content "assistant $i [string repeat {y} 400]"]
}
set before_count [llength [::featherweight::current_messages]]

# Forget what is in memory and show the session again from its file.
set ::featherweight::sessions [dict create]
::featherweight::refresh_session
check "the conversation replays from the session file" \
    {[string first {user 0} [$chat get 1.0 end]] >= 0}
check "the input is the third pane of the same panedwindow" \
    {[llength [.root.pane panes]] == 3 && {.root.input} in [.root.pane panes]}

# A sash sits between the input and Send, as one sits between Conversation and
# Debug. ttk::panedwindow exposes no sash option, so the handle is found
# through identify at the sash position.
set sash_pos [.root.input.p sashpos 0]
check "there is a sash between the input and the Send button" \
    {$sash_pos > 0
        && $sash_pos < [winfo width .root.input.p]
        && [.root.input.p identify $sash_pos 5] ne {}}
check "the Send button spans the height of the input" \
    {[winfo height .root.input.p.send] == [winfo height .root.input.p]}
check "the Send button keeps its own width" \
    {[winfo width .root.input.p.send] == [winfo reqwidth .root.input.p.send]}

# Window resizes feed the input pane, not the button.
set wide_entry [winfo width .root.input.p.e]
set wide_button [winfo width .root.input.p.send]
set wide_window [winfo width .]
wm geometry . [expr {$wide_window + 300}]x[winfo height .]
update
check "resizing the window widens the input, not the button" \
    {[winfo width .root.input.p.e] > $wide_entry
        && [winfo width .root.input.p.send] == $wide_button}
set entry [dict get $::featherweight::W entry]
$entry delete 1.0 end
$entry insert end {some text to select}
event generate $entry <Control-a>
check "Ctrl-A selects all in the input" \
    {[$entry tag ranges sel] ne {}
        && [$entry get sel.first sel.last] eq {some text to select}}
wm geometry . ${wide_window}x[winfo height .]
update

::featherweight::handle_slash_command {/model title/model}
check "/model refreshes the title" \
    {[wm title .] eq "Featherweight - [file tail [pwd]]/ - title/model"}
::featherweight::handle_slash_command {/eval dict set ::featherweight::config model from-eval}
check "/eval refreshes the title" \
    {[wm title .] eq "Featherweight - [file tail [pwd]]/ - from-eval"}
check "the view timestamps each message" \
    {[regexp {\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} [+-]\d{4}} [$chat get 1.0 end]]}
set line_dump [$chat dump -text -tag 1.0 {1.0 lineend}]
set next_dump [$chat dump -text -tag 2.0 {2.0 lineend}]
check "the timestamp has its own tag, on its line above the bold label" \
    {[lsearch -exact $line_dump timestamp] >= 0
        && [lsearch -exact $line_dump role] < 0
        && [lsearch -exact $next_dump role] >= 0}
set sample {0000-00-00 00:00:00 +0000}
set stamp_font [tag_value $chat timestamp -font]
set label_font [tag_value $chat role -font]
check "the timestamp is the size of the message text" \
    {[font measure $stamp_font $sample] == [font measure TkTextFont $sample]}
check "only the label is bold" \
    {[font configure $stamp_font -weight] eq {normal}
        && [font configure $label_font -weight] eq {bold}}
check "the fonts are at the configured size" \
    {[font actual TkTextFont -size] == [dict get $::featherweight::config font_size]
        && [font actual TkDefaultFont -size] == [dict get $::featherweight::config font_size]
        && [font actual TkFixedFont -size] == [dict get $::featherweight::config font_size]}

check "/compact folds the session" \
    {[::featherweight::handle_slash_command {/compact}] == 1}
check "the fold dropped messages" \
    {[llength [::featherweight::current_messages]] < $before_count}
set memory_count [llength [::featherweight::current_messages]]

set after_text [$chat get 1.0 end]
check "the view was refreshed to the folded history" \
    {[string first {[featherweight]} $after_text] >= 0}
check "the folded-away assistant reply is gone from the view" \
    {[string first {assistant 0} $after_text] < 0}
check "the dropped user text is still quoted in the view" \
    {[string first {user 0} $after_text] >= 0}

set ::featherweight::sessions [dict create]
check "the folded history matches what is on disk" \
    {[llength [::featherweight::current_messages]] == $memory_count}

# A model turn can change what the title shows: the code it runs reaches the
# harness through ::run_code::harness, whether to change the model or to cd.
set ::featherweight::busy 1
::featherweight::apply_message [dict create role assistant tool_calls [list \
    [dict create type function id title-check function [dict create name run_code \
        arguments {{"code": "harness {dict set ::featherweight::config model from-tool}"}}]]]]
set ::featherweight::busy 0
check "a model turn refreshes the title" \
    {[wm title .] eq "Featherweight - [file tail [pwd]]/ - from-tool"}

# And the directory half: the title is rebuilt from pwd each time.
file mkdir subdir
set here [pwd]
cd subdir
::featherweight::update_window_title
set dir_title [wm title .]
cd $here
check "the title follows the working directory" \
    {$dir_title eq "Featherweight - subdir/ - [dict get $::featherweight::config model]"}

# A session with nothing to give up must not throw in the interface either.
::featherweight::switch_session stub
::featherweight::append_message [dict create role user content {only words}]
::featherweight::append_message [dict create role assistant content {only reply}]
set stub_count [llength [::featherweight::current_messages]]
set stub_text [$chat get 1.0 end]
check "/compact on a session it cannot halved returns cleanly" \
    {[::featherweight::handle_slash_command {/compact}] == 1 \
        && [llength [::featherweight::current_messages]] == $stub_count}
check "the view is unchanged by the refused fold" \
    {[string trim [$chat get 1.0 end]] eq [string trim $stub_text]}

# A message written before timestamps existed is shown without one.
$chat configure -state normal
$chat delete 1.0 end
$chat configure -state disabled
::featherweight::ui_user {untimed}
check "a message with no time is shown without a timestamp" \
    {[string trim [$chat get 1.0 end]] eq "You\nuntimed"}

# A request or response entry is folded to its header, with a marker that
# opens and closes it again.
set dbg [dict get $::featherweight::W debug]
::featherweight::debug_log request "{\n  \"payload\": true\n}"
set bodies {}
foreach tag [$dbg tag names] {
    if {[string match body* $tag]} { lappend bodies $tag }
}
set body [lindex $bodies end]
set n [string range $body 4 end]
check "a request is logged folded to its header" \
    {[string first {(request) [+]} [$dbg get 1.0 end]] >= 0
        && [string first {payload} [$dbg get 1.0 end]] < 0
        && [tag_value $dbg $body -elide]}
::featherweight::debug_toggle $dbg $n
check "the marker opens it and builds its body" \
    {![tag_value $dbg $body -elide]
        && [string first "(request) \[\u2212\]" [$dbg get 1.0 end]] >= 0
        && [string first {payload} [$dbg get 1.0 end]] >= 0}
::featherweight::debug_toggle $dbg $n
check "and closes it again" \
    {[tag_value $dbg $body -elide]
        && [string first {(request) [+]} [$dbg get 1.0 end]] >= 0}
check "the marker is bound to the toggle" \
    {[string first {debug_toggle} [$dbg tag bind toggle$n <Button-1>]] >= 0}

# A tool call is folded too, with the tool name in its header; a tool note
# stays visible, since there is nothing to fold.
set call [dict create type function id run_code:0 \
    function [dict create name run_code arguments {"code": "puts hi"}]]
::featherweight::debug_log tool "call: $call" run_code
set bodies {}
foreach tag [$dbg tag names] {
    if {[string match body* $tag]} { lappend bodies $tag }
}
set body [lindex $bodies end]
check "a tool call is folded with its name in the header" \
    {[string first {(tool) run_code [+]} [$dbg get 1.0 end]] >= 0
        && [tag_value $dbg $body -elide]}
# The execution is logged as well as the call, and folds the same way.
::featherweight::tool_run_code [dict create code {return ok}]
set bodies {}
foreach tag [$dbg tag names] {
    if {[string match body* $tag]} { lappend bodies $tag }
}
set body [lindex $bodies end]
set tool_n [string range $body 4 end]
check "a tool execution is folded like the call" \
    {[string first {(tool) run_code [+]} [$dbg get 1.0 end]] >= 0
        && [tag_value $dbg $body -elide]
        && [string first {run_code code} [$dbg get 1.0 end]] < 0}
::featherweight::debug_toggle $dbg $tool_n
check "and its body is built when it is opened" \
    {[string first {run_code code} [$dbg get 1.0 end]] >= 0}
::featherweight::debug_toggle $dbg $tool_n
set folded_count [llength $bodies]
::featherweight::debug_log tool {model set to test/model}
set bodies {}
foreach tag [$dbg tag names] {
    if {[string match body* $tag]} { lappend bodies $tag }
}
check "a tool note stays visible" \
    {[llength $bodies] == $folded_count}
# Tk draws an underline in the colour of the tag that sets it, so the marker's
# own tag carries both.
set toggles {}
foreach tag [$dbg tag names] {
    if {[string match toggle* $tag]} { lappend toggles $tag }
}
set last_toggle [lindex $toggles end]
check "the marker's underline matches its text colour" \
    {[tag_value $dbg toggle$n -underline] == 1
        && [tag_value $dbg toggle$n -underlinefg] eq [tag_value $dbg cat_request -foreground]
        && [tag_value $dbg $last_toggle -underlinefg] eq [tag_value $dbg cat_tool -foreground]}

# Attachments go out with the next user message, and are listed in the status
# bar until they do.
set png [file join $::test::work shot.png]
::fileutil::writeFile -encoding binary $png "fake image bytes"
set blob [file join [::featherweight::attachments_dir] [::featherweight::attachment_digest $png]]
::featherweight::handle_slash_command "/attach $png"
check "attach lists the image in the status bar" \
    {[llength $::featherweight::attachments] == 1
        && [string first {(1) shot.png} [[dict get $::featherweight::W status] cget -text]] >= 0}
check "attach stores it under its content hash" \
    {[file exists $blob]}
::featherweight::handle_slash_command "/attach $png"
check "the same picture is stored once, and attached twice" \
    {[llength $::featherweight::attachments] == 2
        && [dict get [lindex $::featherweight::attachments 0] path] eq $blob
        && [dict get [lindex $::featherweight::attachments 1] path] eq $blob}
::featherweight::handle_slash_command {/detach 1}
check "detach drops it from the list and renumbers" \
    {[llength $::featherweight::attachments] == 1
        && [string first {(1) shot.png} [[dict get $::featherweight::W status] cget -text]] >= 0}
check "detach leaves the stored copy, which messages already sent with it need" \
    {[file exists $blob]}
set attached [dict create role user content [list \
    [dict create type text text {look at this}] \
    [dict create type image name shot.png path $blob]]]
check "the request carries an attached image as a data URL" \
    {[string first {image_url} [::featherweight::json_message $attached]] >= 0
        && [string first {base64,} [::featherweight::json_message $attached]] >= 0}
check "an attached image is counted from its shape, not its bytes" \
    {[::featherweight::message_tokens $attached] == 1600 + [::featherweight::estimate_tokens {look at this}]}
check "the report counts staged attachments too" \
    {[string first {staged attachments} [::featherweight::context_report]] >= 0}
check "a message with an image displays it by name" \
    {[string first {[image: shot.png]} [::featherweight::content_display [dict get $attached content]]] >= 0}
set missing [dict create role user content [list \
    [dict create type text text {look at this}] \
    [dict create type image name gone.png path [file join $::test::work gone.png]]]]
check "a missing image is reported, not sent, and never fatal" \
    {[string first {image unavailable: gone.png} [::featherweight::json_message $missing]] >= 0
        && [string first {image_url} [::featherweight::json_message $missing]] < 0}
::featherweight::handle_slash_command {/detach}
check "detach with no argument clears them" \
    {[llength $::featherweight::attachments] == 0
        && [[dict get $::featherweight::W status] cget -text] eq {Ready}}

# A request the network drops is sent again, and gives up after the configured
# number of retries. The endpoint is a dead port, so curl fails locally and
# nothing leaves the machine.
dict set ::featherweight::config endpoint http://127.0.0.1:1/
dict set ::featherweight::config api_key test-key
dict set ::featherweight::config retries 2
dict set ::featherweight::config timeout 5
set dbg [dict get $::featherweight::W debug]
::featherweight::append_message [dict create role user content {hello}]
set ::featherweight::retry_count 0
set ::featherweight::busy 1
::featherweight::request_async
set deadline [expr {[clock milliseconds] + 30000}]
while {$::featherweight::busy && [clock milliseconds] < $deadline} {
    update
    after 25
}
set log_text [$dbg get 1.0 end]
check "a dropped request is retried before giving up" \
    {[string first {retry 1 of 2} $log_text] >= 0
        && [string first {retry 2 of 2} $log_text] >= 0
        && [string first {giving up after 2 retries} $log_text] >= 0}
check "the turn stops once the retries are spent" \
    {$::featherweight::busy == 0}

# A trailing line with an HTTP status and no exit code -- what a curl too
# old for %{exitcode} writes (7.53, for Windows XP) -- must still count as a
# failure when there is no HTTP response at all. Fed through the real reader
# from a file channel, so close stays clean exactly as it does after a
# non-blocking drain.
set xp_reply [file join $::test::work xp-no-exitcode.txt]
::fileutil::writeFile -encoding utf-8 $xp_reply "BODY\n000"
set xp_channel [open $xp_reply r]
set ::featherweight::curl_data($xp_channel) {}
set ::featherweight::request_channels($xp_channel) 1
set ::featherweight::retry_count 0
set ::featherweight::busy 1
::featherweight::request_readable $xp_channel
set xp_retries $::featherweight::retry_count
set xp_busy $::featherweight::busy
set ::featherweight::busy 0
# request_readable already dropped the channel from both arrays on its way out.
unset -nocomplain ::featherweight::curl_data($xp_channel)
unset -nocomplain ::featherweight::request_channels($xp_channel)
check "a response without an exit code retries when no HTTP status came" \
    {$xp_retries == 1 && $xp_busy == 1}

# The retry budget is spent only when a response arrives clean: three
# consecutive 429s with retries set to 2 exhaust the limit (it used to reset
# before the 429 branch, so each one read as "retry 1" forever).
set pane_mark [string length [$dbg get 1.0 end]]
dict set ::featherweight::config retries 2
set ::featherweight::retry_count 0
set ::featherweight::retry_token {}
set ::featherweight::busy 1
set four29 "HTTP/1.1 429 Too Many Requests\r\nX: y\r\n\r\n{}\n429 0 ok"
for {set i 0} {$i < 3} {incr i} {
    set ch429 [file tempfile p429]
    puts -nonewline $ch429 $four29
    flush $ch429
    seek $ch429 0
    set ::featherweight::curl_data($ch429) {}
    set ::featherweight::request_channels($ch429) 1
    ::featherweight::request_readable $ch429
    unset -nocomplain ::featherweight::curl_data($ch429)
    unset -nocomplain ::featherweight::request_channels($ch429)
}
set after_429 [string range [$dbg get 1.0 end] $pane_mark end]
check "a string of 429s exhausts the configured retries" \
    {[string first {giving up after 2 retries} $after_429] >= 0
        && $::featherweight::busy == 0}

# A scheduled retry belongs to the turn that scheduled it: Stop followed by
# Send leaves busy set throughout, so a timer from the stopped turn must not
# start a second request inside the new one. request_async is stood in for,
# so nothing goes on the network.
set ::featherweight::busy 1
set ::featherweight::retry_token current-turn
rename ::featherweight::request_async ::featherweight::request_async_real
proc ::featherweight::request_async {} { set ::test_fired [expr {$::test_fired + 1}] }
set ::test_fired 0
::featherweight::retry_pending left-over-turn
set stale_fired $::test_fired
::featherweight::retry_pending {}
set owned_fired $::test_fired
rename ::featherweight::request_async {}
rename ::featherweight::request_async_real ::featherweight::request_async
set ::featherweight::busy 0
check "a retry left over from a stopped turn does not fire" \
    {$stale_fired == 0}
check "an unowned retry still fires (the seam the tests use)" \
    {$owned_fired == 1}

# New text is followed only when the view already shows its end: a reader in
# the middle keeps their place, and the conversation and the debug log
# answer for themselves. debug_log gates on the config's debug flag.
dict set ::featherweight::config debug true
for {set i 0} {$i < 60} {incr i} {
    ::featherweight::ui_append user "line $i\n"
}
update
$chat yview moveto 0.0
::featherweight::start_at_end
check "the conversation can be started at its end" \
    {[lindex [$chat yview] 1] == 1.0}
$chat yview moveto 0.0
::featherweight::ui_append user {arrived while reading}
check "a message arriving while the conversation is read leaves the view alone" \
    {[lindex [$chat yview] 0] == 0.0
        && [lindex [$chat yview] 1] < 1.0}
$chat yview moveto 1.0
::featherweight::ui_append user {arrived at the bottom}
check "a message arriving at the bottom keeps the reader at the bottom" \
    {[lindex [$chat yview] 1] == 1.0}
for {set i 0} {$i < 40} {incr i} {
    ::featherweight::debug_log debug "log line $i"
}
update
$dbg yview moveto 0.0
::featherweight::debug_log debug {arrived while reading the log}
check "the debug log read in the middle stays put" \
    {[lindex [$dbg yview] 0] == 0.0
        && [lindex [$dbg yview] 1] < 1.0}
$chat yview moveto 0.0
$dbg yview moveto 1.0
::featherweight::ui_append user {one more}
::featherweight::debug_log debug {one more}
check "each view follows its own end, not the other's" \
    {[lindex [$chat yview] 1] < 1.0
        && [lindex [$dbg yview] 1] == 1.0}

# The last screenful pulls along, not only the very end: one line above
# the end used to need a manual scroll. The distances stay clear of the
# exact page edge, where whether the bottom row is touched decides it.
$chat yview moveto 1.0
$chat yview scroll -1 units
set one_up [lindex [$chat yview] 1]
::featherweight::ui_append user {arrived one line above the end}
check "a message arriving one line above the end pulls the view along" \
    {$one_up < 1.0 && [lindex [$chat yview] 1] == 1.0}

$dbg yview moveto 1.0
$dbg yview scroll -1 units
set dbg_one_up [lindex [$dbg yview] 1]
::featherweight::debug_log debug {arrived one line above the end of the log}
check "the debug log pulls along one line above its end too" \
    {$dbg_one_up < 1.0 && [lindex [$dbg yview] 1] == 1.0}

$chat yview moveto 1.0
$chat yview scroll -25 units
::featherweight::ui_append user {arrived past the last screenful}
check "a message arriving past the last screenful leaves the view alone" \
    {[lindex [$chat yview] 1] < 1.0}

# The predicate on a widget of its own, where the two rules that sound
# alike part company. A folded body between the viewport and the end
# leaves many lines below but few rows: counting the lines would say the
# end is far away and refuse to follow -- the fold note's own Thinking
# blocks leave exactly this shape.
text .followprobe -width 40 -height 6
place .followprobe -x 4 -y 4
set probe {}
for {set i 0} {$i < 61} {incr i} { append probe "L$i\n" }
.followprobe insert end $probe
.followprobe tag configure folded -elide 1
.followprobe tag add folded 8.0 58.0
update
.followprobe yview moveto 0.0
check "a folded body below the viewport does not hide the end" \
    {[::featherweight::view_on_last_screen .followprobe] == 1}
.followprobe tag remove folded 8.0 58.0
check "the same view without the fold is far above the end" \
    {[::featherweight::view_on_last_screen .followprobe] == 0}
.followprobe yview moveto 1.0
check "at the end it follows" \
    {[::featherweight::view_on_last_screen .followprobe] == 1}
destroy .followprobe

# The bound: more than 100000 lines below is far without walking them.
text .farprobe -width 40 -height 6
place .farprobe -x 4 -y 4
set far {}
for {set i 0} {$i < 100010} {incr i} { append far "L$i\n" }
.farprobe insert end $far
update
.farprobe yview moveto 0.0
check "more than 100000 lines below the end is far" \
    {[::featherweight::view_on_last_screen .farprobe] == 0}
destroy .farprobe

catch {destroy .}

test::finish
