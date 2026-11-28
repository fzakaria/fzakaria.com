---
layout: post
title: "A purely functional version control system"
date: 2026-12-14 18:00 -0800
excerpt_separator: <!--more-->
---

Let's try something different this time.

I remember reading [@djb](https://cr.yp.to/) describe a system called [redo](https://cr.yp.to/redo.html): an alternative to Makefiles. It offered no source, but described the properties and user experience it aimed to provide. The lure had been cast. The pages were enough: [@apenwarr](https://apenwarr.ca/) took that inspiration and implemented [his own version of it](https://github.com/apenwarr/redo).

<!--more-->

I have been publishing my own ideas and projects but people can't help but comment on discussing whether it was AI-generated and to what extent. The conversation often misses the point: the ideas themselves and the systems they inspire are what matter.

Below I will explore the idea of a purely functional version control system I have named `drvcs` and how it differs from traditional systems like Git. As of now, I have not published the implementation, to try and combat the $$P(doom)$$ crowd.

Okay back to the purely functional version control system.

We have already agreed that it's silly to check in generated files like `a.out` and delete the `Makefile`. Anything that is a derived artifact should not be checked in. We view such creations as a pure function of their inputs.

Why is that any different for source code?

Every edit to source is also a derived artifact: $$\text{new source} = f(\text{old source}, \text{edit})$$

Historically, the challenge has been making the edit repeatable and reproducible, so there was no easy way to encode the edit as a pure function.

Nix makes that easy.

Why would we want to treat source code edits as pure functions as well?

```python
# api.py
def fetch(timeout):
    # other stuff ...
    return timeout
```

You decide that `timeout` should be called `deadline` and create a new commit.

```console
$ sed -i s/timeout/deadline/g *.py
```

Meanwhile somebody else has added a new caller to `fetch`.

```python
# cli.py
from api import fetch

fetch(timeout=5)
```

You merge.

```console
$ git merge rename
Merge made by the 'ort' strategy.
 api.py | 4 ++--
 1 file changed, 2 insertions(+), 2 deletions(-)

$ python3 cli.py
Traceback (most recent call last):
  File "…/cli.py", line 3, in <module>
    fetch(timeout=5)
    ~~~~~^^^^^^^^^^^
TypeError: fetch() got an unexpected keyword argument 'timeout'
```
[![KC Green's dog sits in a room on fire. "Merged without conflicts."](/assets/images/drvcs_fine_meme.png)](https://gunshowcomic.com/648)
{: style="--image-width: 19rem"}

This shouldn't be a revelation. This type of problem has always existed for distributed version control systems and has become the motivation for the current appeal of _merge queues_.

Git doesn't know our intent; it only sees the changes to the files.

> **Aside**
> Yes, I understand in this case that the `sed` command is overly broad.
> You can imagine replacing it with AST transformations that only rename the relevant identifiers
> such that the intent is even more explicit and less prone to accidental breakage.
{: .alert .alert-note }

Nix was first announced to the world as a purely functional package manager.[^thesis] The central idea was viewing the creation of "packages" as pure functions: given the same inputs, they always produce the same outputs. Nix calls one of these functions, with its inputs pinned, a _derivation_.

We can view a commit in the same way: it is a pure function from one file tree to the next. Given the same parent commit and the same changes, it will always produce the same child commit.

[^thesis]: This title is a play on the Nix thesis: [The Purely Functional Software Deployment Model](https://edolstra.github.io/pubs/phd-thesis.pdf).

In a purely functional version control system, a commit is a derivation. The derivation links to its parent commit(s). Its [`builder`](https://nix.dev/manual/nix/2.35/store/derivation/#builder) is the script that produces the new files from the parent's files.

We can create commits by simply providing the command that will be used as the `builder` for the derivation. The current working directory's files are used as the inputs to the derivation by default.

I built this demo using [jj-lib](https://crates.io/crates/jj-lib) and creating a new backend.
{: .aside}

```console
$ jj drv --with nixpkgs#gnused -- 'sed -i s/timeout/deadline/g *.py'
tool: gnused-4.10
1 file changed

$ jj log -r ::@-
○  sstoyuzl farid@example.com 2026-12-14 17:20:59 40b8fc86 (recipe)
│  sed -i s/timeout/deadline/g *.py
○  sztxqmzy farid@example.com 2026-12-14 17:20:49 main a77bef0b
│  Add the API
◆  zzzzzzzz root() 00000000
```

The quotes for `*.py` ensure that the shell does not expand the wildcard before it is passed to the `sed` command.
{: .aside}

drvcs records the command as the commit: a `.drv` file in the Nix store.

<figure>
<svg viewBox="0 0 560 476" role="img" aria-label="An animated diagram of one commit in the Nix store. A line of jj log with commit ID 40b8fc86 corresponds to the store path 02b7j0g2-commit.drv: the ID and the path's hash are the same 20 bytes. The derivation holds the commit's description and author, a base that is the files of the parent commit's derivation, a script called edit.sh whose one line is the sed command, and a PATH with GNU sed on it. Building the derivation copies the parent's files, runs the script and keeps the result as the store path lvfbwlyx-commit, which holds api.py, flake.lock and flake.nix." style="display:block;width:100%;max-width:30rem;margin:0 auto;height:auto;font-family:var(--mono)">
  <style>
    @media (prefers-reduced-motion: reduce) { .cd-move { display: none } }
  </style>
  <defs>
    <path id="cd-p1" d="M178 46V84"/>
    <path id="cd-p2" d="M78 232V268"/>
    <path id="cd-p3" d="M268 232V268"/>
    <path id="cd-p4" d="M470 232V268"/>
    <path id="cd-p5" d="M78 324V372"/>
    <path id="cd-p6" d="M268 324V372"/>
    <path id="cd-p7" d="M470 324V372"/>
  </defs>
  <g fill="none" stroke="var(--ink-muted, #565046)" stroke-width="1.3">
    <path d="M178 46V84M78 232V268M268 232V268M470 232V268"/>
    <path d="M174 77l4 7 4-7M74 261l4 7 4-7M264 261l4 7 4-7M466 261l4 7 4-7"/>
  </g>
  <g fill="none" stroke="var(--accent, #9e3413)" stroke-width="1.3">
    <path d="M78 324V372M268 324V372M470 324V372" stroke-dasharray="5 4"/>
    <path d="M74 365l4 7 4-7M264 365l4 7 4-7M466 365l4 7 4-7"/>
  </g>
  <g font-size="12" fill="var(--ink, #1a1815)">
    <rect x="10" y="10" width="540" height="36" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <text x="24" y="33">○  sstoyuzl  <tspan fill="var(--accent, #9e3413)" font-weight="bold">40b8fc86</tspan>  sed -i s/timeout/deadline/g *.py</text>
    <text x="538" y="33" text-anchor="end" fill="var(--ink-muted, #565046)" font-size="11">jj log</text>
    <text x="190" y="70" fill="var(--ink-muted, #565046)" font-size="11">the same hash: hex in jj, base-32 in Nix</text>

    <rect x="10" y="84" width="540" height="148" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <path d="M10 112H550" stroke="var(--ink-muted, #565046)" stroke-width="1"/>
    <text x="24" y="103">/nix/store/<tspan fill="var(--accent, #9e3413)" font-weight="bold">02b7j0g2</tspan>…-commit.drv</text>
    <g fill="var(--ink-muted, #565046)">
      <text x="24" y="134">description</text>
      <text x="24" y="154">author</text>
      <text x="24" y="174">base</text>
      <text x="24" y="194">script</text>
      <text x="24" y="214">PATH</text>
    </g>
    <text x="130" y="134">sed -i s/timeout/deadline/g *.py</text>
    <text x="130" y="154">Farid Zakaria, 2026-12-14</text>
    <text x="130" y="174">the files of mq4r9c8d…-commit.drv</text>
    <text x="130" y="194">/nix/store/a06pk3cg…-edit.sh</text>
    <text x="130" y="214">/nix/store/r3fwyjb1…-gnused-4.10/bin, coreutils</text>

    <g fill="var(--ink-muted, #565046)" font-size="11">
      <text x="88" y="254">base</text>
      <text x="278" y="254">script</text>
      <text x="480" y="254">PATH</text>
    </g>

    <rect x="10" y="268" width="140" height="56" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <text x="17" y="290" font-size="10">mq4r9c8d…-commit.drv</text>
    <text x="17" y="310" fill="var(--ink-muted, #565046)" font-size="11">Add the API</text>

    <rect x="158" y="268" width="222" height="56" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <text x="168" y="290" font-size="10.5">a06pk3cg…-edit.sh</text>
    <text x="168" y="310" font-size="10.5" fill="var(--accent, #9e3413)">sed -i s/timeout/deadline/g *.py</text>

    <rect x="390" y="268" width="160" height="56" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <text x="400" y="290" font-size="10.5">r3fwyjb1…-gnused-4.10</text>
    <text x="400" y="310" fill="var(--ink-muted, #565046)" font-size="11">the only tool</text>

    <text x="92" y="352" fill="var(--accent, #9e3413)">nix build</text>

    <rect x="10" y="372" width="540" height="92" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--accent, #9e3413)" stroke-width="2" stroke-dasharray="5 4"/>
    <text x="24" y="394">/nix/store/lvfbwlyx…-commit</text>
    <text x="538" y="394" text-anchor="end" fill="var(--ink-muted, #565046)" font-size="11">the parent's files, after the script ran</text>
    <text x="24" y="420">api.py</text>
    <text x="24" y="438">flake.lock</text>
    <text x="24" y="456">flake.nix</text>
    <text x="150" y="420" fill="var(--ink-muted, #565046)" font-size="11">def fetch(<tspan fill="var(--accent, #9e3413)">deadline</tspan>):</text>
    <text x="150" y="436" fill="var(--ink-muted, #565046)" font-size="11" xml:space="preserve">    return <tspan fill="var(--accent, #9e3413)">deadline</tspan></text>
  </g>
  <rect class="cd-move" x="8" y="8" width="544" height="40" rx="6" fill="none" stroke="var(--accent, #9e3413)" stroke-width="2" opacity="0"><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0;0.02;0.1;0.12;1"/></rect>
  <circle class="cd-move" r="4.5" fill="var(--accent, #9e3413)"><animateMotion dur="10s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;0.06;0.16;1"><mpath href="#cd-p1"/></animateMotion><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.06;0.064;0.156;0.16;1"/></circle>
  <rect class="cd-move" x="8" y="82" width="544" height="152" rx="6" fill="none" stroke="var(--accent, #9e3413)" stroke-width="2" opacity="0"><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.16;0.18;0.3;0.32;1"/></rect>
  <circle class="cd-move" r="4.5" fill="var(--accent, #9e3413)"><animateMotion dur="10s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;0.3;0.38;1"><mpath href="#cd-p2"/></animateMotion><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.3;0.304;0.376;0.38;1"/></circle>
  <circle class="cd-move" r="4.5" fill="var(--accent, #9e3413)"><animateMotion dur="10s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;0.3;0.38;1"><mpath href="#cd-p3"/></animateMotion><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.3;0.304;0.376;0.38;1"/></circle>
  <circle class="cd-move" r="4.5" fill="var(--accent, #9e3413)"><animateMotion dur="10s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;0.3;0.38;1"><mpath href="#cd-p4"/></animateMotion><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.3;0.304;0.376;0.38;1"/></circle>
  <rect class="cd-move" x="8" y="266" width="144" height="60" rx="6" fill="none" stroke="var(--accent, #9e3413)" stroke-width="2" opacity="0"><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.38;0.4;0.52;0.54;1"/></rect>
  <rect class="cd-move" x="156" y="266" width="226" height="60" rx="6" fill="none" stroke="var(--accent, #9e3413)" stroke-width="2" opacity="0"><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.38;0.4;0.52;0.54;1"/></rect>
  <rect class="cd-move" x="388" y="266" width="164" height="60" rx="6" fill="none" stroke="var(--accent, #9e3413)" stroke-width="2" opacity="0"><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.38;0.4;0.52;0.54;1"/></rect>
  <circle class="cd-move" r="4.5" fill="var(--accent, #9e3413)"><animateMotion dur="10s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;0.52;0.66;1"><mpath href="#cd-p5"/></animateMotion><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.52;0.524;0.656;0.66;1"/></circle>
  <circle class="cd-move" r="4.5" fill="var(--accent, #9e3413)"><animateMotion dur="10s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;0.52;0.66;1"><mpath href="#cd-p6"/></animateMotion><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.52;0.524;0.656;0.66;1"/></circle>
  <circle class="cd-move" r="4.5" fill="var(--accent, #9e3413)"><animateMotion dur="10s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;0.52;0.66;1"><mpath href="#cd-p7"/></animateMotion><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.52;0.524;0.656;0.66;1"/></circle>
  <rect class="cd-move" x="8" y="370" width="544" height="96" rx="6" fill="none" stroke="var(--accent, #9e3413)" stroke-width="2" opacity="0"><animate attributeName="opacity" dur="10s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.66;0.68;0.88;0.9;1"/></rect>
</svg>
</figure>

Derivations crucially are only recipes for building files, not the files themselves. We have to materialize our repository's next state by building the derivation with `nix build`.

Ideally, every commit can be represented by a command. Frontier models have [started to use `bash` even for file changes](https://www.philschmid.de/superhuman-bash), rather than the edit operations a harness provides.

The purely functional approach to version control works even with hand edits that are not initially scripted.

```console
$ jj st
Working copy changes:
M api.py
A bin/run
A cli.py
D notes.txt
A start

$ jj commit -m 'Add a command line'
```

When a commit is made, jj takes a snapshot of the working copy and drvcs produces a script that can reproduce the changes by comparing the new state with the parent's files.

```console
$ jj nix script -r @-
rm -rf -- 'api.py'
rm -rf -- 'notes.txt'
install -D -m 444 -- /nix/store/1gp0r298…-file 'api.py'
install -D -m 555 -- /nix/store/ababaqaf…-file 'bin/run'
install -D -m 444 -- /nix/store/2pq68s9i…-file 'cli.py'
ln -s -- 'bin/run' 'start'
```

<figure>
<svg viewBox="0 0 560 420" role="img" aria-label="An animated diagram of a hand edit. On the left are the parent's files, api.py and notes.txt. On the right is the working copy: api.py changed, notes.txt deleted, and bin/run, cli.py and the symlink start added. Below is the script drvcs wrote, with each change highlighted next to its lines: rm and install for the changed api.py, rm for the deleted notes.txt, install with mode 555 for the executable bin/run, install for cli.py, and ln -s for the symlink. The install line for api.py points at the store path 1gp0r298-file, which holds the whole new api.py." style="display:block;width:100%;max-width:30rem;margin:0 auto;height:auto;font-family:var(--mono)">
  <style>
    @media (prefers-reduced-motion: reduce) { .he-move { display: none } }
  </style>
  <defs>
    <path id="he-p1" d="M206 66H352"/>
    <path id="he-p2" d="M450 122V160"/>
    <path id="he-p3" d="M514 232H532V330"/>
  </defs>
  <g fill="none" stroke="var(--ink-muted, #565046)" stroke-width="1.3">
    <path d="M206 66H352M450 122V160"/>
    <path d="M345 62l7 4-7 4M446 153l4 7 4-7"/>
  </g>
  <g font-size="12" fill="var(--ink, #1a1815)">
    <rect x="10" y="10" width="196" height="112" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <text x="22" y="30" fill="var(--ink-muted, #565046)" font-size="11">the parent's files</text>
    <text x="38" y="56">api.py</text>
    <text x="38" y="74">notes.txt</text>

    <text x="279" y="56" text-anchor="middle" fill="var(--ink-muted, #565046)" font-size="11">you edit files</text>

    <rect x="352" y="10" width="198" height="112" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <text x="364" y="30" fill="var(--ink-muted, #565046)" font-size="11">your working copy</text>
    <g fill="var(--accent, #9e3413)" font-weight="bold">
      <text x="364" y="52">~</text>
      <text x="364" y="68">-</text>
      <text x="364" y="84">+</text>
      <text x="364" y="100">+</text>
      <text x="364" y="116">+</text>
    </g>
    <text x="380" y="52">api.py</text>
    <text x="380" y="68" fill="var(--ink-muted, #565046)" text-decoration="line-through">notes.txt</text>
    <text x="380" y="84">bin/run</text>
    <text x="380" y="100">cli.py</text>
    <text x="380" y="116">start -&gt; bin/run</text>

    <text x="438" y="146" text-anchor="end" fill="var(--ink-muted, #565046)" font-size="11">jj takes a snapshot, drvcs writes the difference down</text>

    <rect x="10" y="160" width="540" height="130" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <text x="22" y="180" font-size="11">/nix/store/2zm7v44f…-edit.sh</text>
    <path d="M10 188H550" stroke="var(--ink-muted, #565046)" stroke-width="1"/>
    <g fill="var(--accent, #9e3413)" font-size="10.5">
      <text x="22" y="206">changed</text>
      <text x="22" y="221">deleted</text>
      <text x="22" y="236">changed</text>
      <text x="22" y="251">added, executable</text>
      <text x="22" y="266">added</text>
      <text x="22" y="281">symlink</text>
    </g>
    <g font-size="10.5">
      <text x="142" y="206">rm -rf -- 'api.py'</text>
      <text x="142" y="221">rm -rf -- 'notes.txt'</text>
      <text x="142" y="236">install -D -m 444 -- <tspan fill="var(--accent, #9e3413)">/nix/store/1gp0r298…-file</tspan> 'api.py'</text>
      <text x="142" y="251">install -D -m 555 -- /nix/store/ababaqaf…-file 'bin/run'</text>
      <text x="142" y="266">install -D -m 444 -- /nix/store/2pq68s9i…-file 'cli.py'</text>
      <text x="142" y="281">ln -s -- 'bin/run' 'start'</text>
    </g>
    <g fill="none" stroke="var(--accent, #9e3413)" stroke-width="1.3">
      <path d="M514 232H532V330"/>
      <path d="M528 323l4 7 4-7"/>
    </g>

    <rect x="130" y="330" width="420" height="80" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--accent, #9e3413)"/>
    <text x="142" y="350" font-size="11">/nix/store/1gp0r298…-file</text>
    <text x="538" y="350" text-anchor="end" fill="var(--ink-muted, #565046)" font-size="11">the whole new api.py</text>
    <path d="M130 358H550" stroke="var(--accent, #9e3413)" stroke-width="1"/>
    <text x="142" y="378" font-size="11">def fetch(timeout):</text>
    <text x="142" y="394" font-size="11" xml:space="preserve">    return timeout  # seconds</text>
  </g>
  <circle class="he-move" r="4.5" fill="var(--accent, #9e3413)"><animateMotion dur="13s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;0;0.1077;1"><mpath href="#he-p1"/></animateMotion><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="1;1;0;0" keyTimes="0;0.1037;0.1077;1"/></circle>
  <rect class="he-move" x="350" y="8" width="202" height="116" rx="6" fill="none" stroke="var(--accent, #9e3413)" stroke-width="2" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.0923;0.1123;0.1492;0.1692;1"/></rect>
  <circle class="he-move" r="4.5" fill="var(--accent, #9e3413)"><animateMotion dur="13s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;0.1538;0.2308;1"><mpath href="#he-p2"/></animateMotion><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.1538;0.1578;0.2268;0.2308;1"/></circle>
  <rect class="he-move" x="358" y="40" width="186" height="16" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.2308;0.2508;0.3338;0.3538;1"/></rect>
  <rect class="he-move" x="16" y="195" width="528" height="15" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.2308;0.2508;0.3338;0.3538;1"/></rect>
  <rect class="he-move" x="16" y="225" width="528" height="15" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.2308;0.2508;0.3338;0.3538;1"/></rect>
  <rect class="he-move" x="358" y="56" width="186" height="16" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.3538;0.3738;0.4569;0.4769;1"/></rect>
  <rect class="he-move" x="16" y="210" width="528" height="15" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.3538;0.3738;0.4569;0.4769;1"/></rect>
  <rect class="he-move" x="358" y="72" width="186" height="16" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.4769;0.4969;0.58;0.6;1"/></rect>
  <rect class="he-move" x="16" y="240" width="528" height="15" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.4769;0.4969;0.58;0.6;1"/></rect>
  <rect class="he-move" x="358" y="88" width="186" height="16" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.6;0.62;0.7031;0.7231;1"/></rect>
  <rect class="he-move" x="16" y="255" width="528" height="15" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.6;0.62;0.7031;0.7231;1"/></rect>
  <rect class="he-move" x="358" y="104" width="186" height="16" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.7231;0.7431;0.8262;0.8462;1"/></rect>
  <rect class="he-move" x="16" y="270" width="528" height="15" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.7231;0.7431;0.8262;0.8462;1"/></rect>
  <rect class="he-move" x="16" y="225" width="528" height="15" rx="3" fill="var(--accent-wash, #9e34131f)" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.8462;0.8662;0.9492;0.9692;1"/></rect>
  <circle class="he-move" r="4.5" fill="var(--accent, #9e3413)"><animateMotion dur="13s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;0.8462;0.9231;1"><mpath href="#he-p3"/></animateMotion><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.8462;0.8502;0.9191;0.9231;1"/></circle>
  <rect class="he-move" x="128" y="328" width="424" height="84" rx="6" fill="none" stroke="var(--accent, #9e3413)" stroke-width="2" opacity="0"><animate attributeName="opacity" dur="13s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.8923;0.9123;0.9646;0.9846;1"/></rect>
</svg>
</figure>

This is tractable because there are only a few kinds of changes that can occur to the filesystem: adding, modifying, or deleting files and directories, changing executable bits, and creating symlinks.

> **Aside**
> I have chosen to store full copies of files rather than diffs, as this simplifies the logic for handling changes and ensures that each snapshot is self-contained, but I believe there is an opportunity to use patch theory, similar to [Pijul](https://pijul.org/).
{: .alert .alert-note }

Okay, what did we gain by having a purely functional approach to version control?

We get to reason about changes from their intent. The simplest example is having them re-run the same action after having been rebased onto a different parent.

```console
$ jj rebase -s sstoyuzl -d main
Rebased 1 commits to destination.
replayed  sstoyuzl  sed -i s/timeout/deadline/g *.py  (1 -> 2 paths)
  + cli.py

$ jj file show -r sstoyuzl cli.py
from api import fetch

fetch(deadline=5)
```
{: data-mark="3-4"}

The commands are run within the Nix sandbox, ensuring that they only have access to their declared inputs and that their outputs are reproducible.

This produces some really fun new ways to work with codebases. You can leave commands, such as formatters or code generators, at the top of a branch and have them automatically re-run whenever their ancestors change.

```console
$ jj new --insert-before sstoyuzl -m 'Add a worker'
$ printf 'from api import fetch\n\nfetch(timeout=30)\n' > worker.py
$ jj st
Rebased 1 descendant commits onto updated working copy.
Working copy changes:
A worker.py
replayed  sstoyuzl  sed -i s/timeout/deadline/g *.py  (2 -> 3 paths)
  + worker.py
```
{: data-mark="7-8"}

Turns out we can even apply build theory to our version control system to avoid re-running commands whose inputs haven't changed: early cutoff optimization.

Each commit in drvcs is a content-addressed derivation in Nix. If you rebase a very long chain of commits and a rebuilt commit produces the same files as before, every commit after it is reused from the Nix store without rebuilding.

The design space of having a purely functional version control system is rich. I'm surprised by the overlap and have been having a lot of fun exploring the possibilities it opens up.

Here are some small examples of the principles in action.

You can verify a commit by rebuilding it in a clean environment and checking that the outputs match what the commit claims to have produced. 
If someone ran a huge formatting command, you don't want to manually inspect the thousands of files it touched.

```console
$ jj verify rqwkypxx
rqwkypxx  ruff format --no-cache .                  ok
```

You can build non-hermetic commits by leveraging bash features like `$RANDOM` or reading the current time.
{: .aside }

Now that the source code is a byproduct of a purely functional build, you can treat it as a cache. My GitHub is actually [cache.nixos.org](https://cache.nixos.org). The commit itself contains all the information needed to reproduce the codebase.

<figure>
<svg viewBox="0 0 560 192" role="img" aria-label="An animated diagram of what a commit keeps. The store path y4h4zlvb-commit.drv refers to its parent's commit.drv, to edit.sh and to ruff. A dashed arrow labelled nix build leads from the derivation to the commit's 1,001 files. Nothing refers to the files: they fade out, and a dot travelling along the nix build arrow brings them back." style="display:block;width:100%;max-width:30rem;margin:0 auto;height:auto;font-family:var(--mono)">
  <style>
    @media (prefers-reduced-motion: reduce) { .cf-move { display: none } }
  </style>
  <defs>
    <path id="cf-p1" d="M280 50V130"/>
  </defs>
  <g fill="none" stroke="var(--ink-muted, #565046)" stroke-width="1.3">
    <path d="M170 32H142M390 26H420M390 38Q408 38 412 62H420"/>
    <path d="M149 28l-7 4 7 4M413 22l7 4-7 4M413 58l7 4-7 4"/>
    <path d="M280 50V130" stroke="var(--accent, #9e3413)" stroke-dasharray="5 4"/>
    <path d="M276 123l4 7 4-7" stroke="var(--accent, #9e3413)"/>
  </g>
  <g font-size="12" fill="var(--ink, #1a1815)" text-anchor="middle">
    <rect x="10" y="14" width="132" height="36" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <text x="76" y="37" font-size="11">parent commit.drv</text>
    <rect x="170" y="14" width="220" height="36" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <text x="280" y="37">y4h4zlvb…-commit.drv</text>
    <rect x="420" y="8" width="130" height="32" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <text x="485" y="29">edit.sh</text>
    <rect x="420" y="48" width="130" height="32" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--ink-muted, #565046)"/>
    <text x="485" y="69">ruff-0.17.4</text>
    <text x="485" y="104" fill="var(--ink-muted, #565046)" font-size="11">25 bytes of command,</text>
    <text x="485" y="120" fill="var(--ink-muted, #565046)" font-size="11">83 MB of formatter</text>
    <text x="322" y="96" fill="var(--accent, #9e3413)">nix build</text>
    <rect x="170" y="130" width="220" height="46" rx="5" fill="var(--paper, #f5f2ec)" stroke="var(--accent, #9e3413)" stroke-width="2" stroke-dasharray="5 4"/>
    <text x="280" y="158">1,001 files</text>
  </g>
  <rect class="cf-move" x="166" y="126" width="228" height="54" fill="var(--paper, #f5f2ec)" opacity="0"><animate attributeName="opacity" dur="12s" repeatCount="indefinite" values="0;0;0.92;0.92;0;0" keyTimes="0;0.2;0.3;0.62;0.7;1"/></rect>
  <circle class="cf-move" r="4.5" fill="var(--accent, #9e3413)"><animateMotion dur="12s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;0.5333;0.6667;1"><mpath href="#cf-p1"/></animateMotion><animate attributeName="opacity" dur="12s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.5333;0.5373;0.6627;0.6667;1"/></circle>
  <rect class="cf-move" x="168" y="128" width="224" height="50" rx="6" fill="none" stroke="var(--accent, #9e3413)" stroke-width="2" opacity="0"><animate attributeName="opacity" dur="12s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;0.6667;0.6867;0.78;0.8;1"/></rect>
</svg>
</figure>

Agents are running a dizzying array of commands to produce our codebases, and we throw the commands away. That is like committing `a.out` and deleting the `Makefile`. The history of those commands is how you understand why each change was made, and agent-driven development is producing more of it every day.

Nix made us rethink how we build packages and development environments. [Software purpose-built for Nix]({% post_url 2026-12-04-software-purpose-built-for-nix %}) lets us rethink everything from the ground up, including version control.

djb's pages were enough for Avery, who then went on to become the CEO of Tailscale. Perhaps in this instance correlation _is_ causation, and you will be inspired to write your own implementation of a purely functional version control system.

I hope my lure is enough for you. I can't promise the CEO part.