---
layout: post
title: "Poor man's dynamic derivations"
date: 2026-12-12 10:00 -0800
excerpt_separator: <!--more-->
---

Traditional Nix is all about derivations: pure functions from inputs to outputs. We refer to such systems as Applicative build systems, following the [Build Systems à la Carte paper](https://www.microsoft.com/en-us/research/wp-content/uploads/2018/03/build-systems.pdf): you can compose derivations, but you cannot have the structure of the build graph depend on the results of builds.[^applicative]

[^applicative]: Technically the paper classifies Nix as a Monadic build system with import-from-derivation, but in practice it behaves as an Applicative build system since Nixpkgs disables that feature.

<!--more-->

What if you need the build graph to depend on the results of running a program? What if we want a Monadic build system, where the structure of the build graph can be determined dynamically?

The new experimental [dynamic derivations]({% post_url 2025-03-10-an-early-look-at-nix-dynamic-derivations %}) feature allows the structure of the build graph to depend on the results of running a program. If I don't want to wait for that feature to mature, what else can I do?

Nix has always had [import-from-derivation]({% post_url 2020-10-20-nix-parallelism-import-from-derivation %}) (IFD) as a way to run a program during evaluation and use its output as an input to other derivations. The downside is that it pauses the evaluator to run the build, so it is **forbidden in Nixpkgs**.

Can we cheat and run a program during evaluation, without tripping the IFD restriction for a build?

Turns out there is a way to bypass the import-from-derivation limitation and yet still run a program during evaluation, capturing its output as an input to other derivations: `builtins.exec`.[^unsafe]

[^unsafe]: `builtins.exec` requires the `allow-unsafe-native-code-during-evaluation` setting to be enabled.

It was never really a solution to import-from-derivation because you cannot control the determinism of the program being run: if it produces different outputs on different runs, the evaluation will not be reproducible.

A fork of Nix, [Determinate Nix](https://determinate.systems/), added support for WebAssembly to run programs deterministically during evaluation, `builtins.wasm`, but it's clunky and slow, and the programs must be available as WebAssembly modules.

Wouldn't it be great if we could run a "normal" program during evaluation, at near native speed, capture its output, and still have reproducible builds?

💡 [Rewind](https://rewindvm.dev) is a deterministic VM. The CPU model, the clock, the kernel's randomness and the thread schedule are inputs that the command line pins, so the same command gives the same run. If we run a program inside Rewind, _we are guaranteed_ to get the same output every time, making the evaluation reproducible.

_Pure exec._


<figure>
<svg viewBox="0 0 680 318" role="img"
     style="display:block;margin-inline:auto;max-width:42rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Three lanes, each with an evaluator row above a builder row. Import from derivation: evaluate, then the generator runs as a build, then evaluate again, then the build. Dynamic derivations: evaluate, then the generator runs as a build and writes a dynamic .drv, then the build of that .drv, with no second evaluation. Pure exec: evaluate, the generator runs in a VM on the evaluator's row, evaluate again, then the build. A dot travels along each lane.">
  <defs>
    <marker id="pmdd-arrow" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto">
      <path d="M0,0 L10,5 L0,10 z" fill="var(--ink-muted)"/>
    </marker>
    <path id="pmdd-ifd" d="M160,62 H248.4 L309.6,96 H418.4 L479.6,62 H518.4 L579.6,96 H664"/>
    <path id="pmdd-dyn" d="M160,160 H248.4 L309.6,194 H664"/>
    <path id="pmdd-vm" d="M160,258 H518.4 L579.6,292 H664"/>
  </defs>
  <g font-size="11" fill="var(--ink)">
    <g fill="var(--ink-muted)" font-size="9.5">
      <text x="152" y="66" text-anchor="end">evaluator</text>
      <text x="152" y="100" text-anchor="end">builder</text>
      <text x="152" y="164" text-anchor="end">evaluator</text>
      <text x="152" y="198" text-anchor="end">builder</text>
      <text x="152" y="262" text-anchor="end">evaluator</text>
      <text x="152" y="296" text-anchor="end">builder</text>
    </g>

    <text x="10" y="40" font-weight="bold">Import from derivation</text>
    <rect x="160" y="50" width="110" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="215" y="66" text-anchor="middle">evaluate</text>
    <rect x="280" y="84" width="160" height="24" rx="4" fill="none" stroke="var(--accent)" stroke-width="1.6"/>
    <text x="360" y="100" text-anchor="middle" fill="var(--accent)">generator, as a build</text>
    <rect x="450" y="50" width="90" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="495" y="66" text-anchor="middle">evaluate</text>
    <rect x="550" y="84" width="114" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="607" y="100" text-anchor="middle">build</text>
    <path d="M270,74 L288,84" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#pmdd-arrow)"/>
    <path d="M440,84 L458,74" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#pmdd-arrow)"/>
    <path d="M540,74 L558,84" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#pmdd-arrow)"/>

    <text x="10" y="138" font-weight="bold">Dynamic derivations</text>
    <rect x="160" y="148" width="110" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="215" y="164" text-anchor="middle">evaluate</text>
    <rect x="280" y="182" width="160" height="24" rx="4" fill="none" stroke="var(--accent)" stroke-width="1.6"/>
    <text x="360" y="198" text-anchor="middle" fill="var(--accent)">generator, as a build</text>
    <rect x="450" y="182" width="90" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="495" y="198" text-anchor="middle">dynamic .drv</text>
    <rect x="550" y="182" width="114" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="607" y="198" text-anchor="middle">build</text>
    <path d="M270,172 L288,182" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#pmdd-arrow)"/>

    <text x="10" y="236" font-weight="bold">Pure exec</text>
    <rect x="160" y="246" width="110" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="215" y="262" text-anchor="middle">evaluate</text>
    <rect x="280" y="246" width="160" height="24" rx="4" fill="none" stroke="var(--accent)" stroke-width="1.6"/>
    <text x="360" y="262" text-anchor="middle" fill="var(--accent)">generator, in a VM</text>
    <rect x="450" y="246" width="90" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="495" y="262" text-anchor="middle">evaluate</text>
    <rect x="550" y="280" width="114" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="607" y="296" text-anchor="middle">build</text>
    <path d="M540,270 L558,280" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#pmdd-arrow)"/>
  </g>
  <g fill="var(--accent)">
    <circle r="4.5"><animateMotion dur="7s" repeatCount="indefinite"><mpath href="#pmdd-ifd"/></animateMotion></circle>
    <circle r="4.5"><animateMotion dur="7s" repeatCount="indefinite"><mpath href="#pmdd-dyn"/></animateMotion></circle>
    <circle r="4.5"><animateMotion dur="7s" repeatCount="indefinite"><mpath href="#pmdd-vm"/></animateMotion></circle>
  </g>
</svg>
</figure>

What is our new _pure exec_ executing though? If we provide any derivation as input, it may run the complete build of that derivation during evaluation via import-from-derivation, which is exactly what we want to avoid.

There is a loophole! 🤫

We can already execute `builtins.fetchurl` or `builtins.fetchGit` during evaluation, because a fetch is not a build. The same holds for a store path. If we give Nix a store path, Nix substitutes the path and its closure from a binary cache during evaluation, **without import-from-derivation**.

```nix
let
  yq = "/nix/store/d85m0f9bizhgn2cp3smldfg516wdiink-yq-go-4.54.1";
in
builtins.appendContext yq { ${yq}.path = true; }
```

<figure>
<svg viewBox="0 0 680 172" role="img"
     style="display:block;margin-inline:auto;max-width:42rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Two routes to having yq in the store during evaluation. Build it yourself: pkgs.yq-go, its derivation, build, and a barrier marked refused, IFD is off. Fetch what Hydra built: the multiverse, its store path, substitute, and an arrow that arrives. A dot runs along each route; the first stops at the barrier and the second gets through.">
  <defs>
    <marker id="pmdd-tip" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto">
      <path d="M0,0 L10,5 L0,10 z" fill="var(--ink-muted)"/>
    </marker>
    <path id="pmdd-front" d="M20,50 H448"/>
    <path id="pmdd-hole" d="M20,140 H410 L530,106"/>
  </defs>
  <g font-size="11" fill="var(--ink)">
    <text x="20" y="24" font-weight="bold">Build it yourself</text>
    <rect x="20" y="38" width="110" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="75" y="54" text-anchor="middle">pkgs.yq-go</text>
    <rect x="160" y="38" width="110" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="215" y="54" text-anchor="middle">its derivation</text>
    <rect x="300" y="38" width="110" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="355" y="54" text-anchor="middle">build</text>
    <path d="M130,50 H158" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#pmdd-tip)"/>
    <path d="M270,50 H298" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#pmdd-tip)"/>
    <path d="M410,50 H448" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#pmdd-tip)"/>
    <path d="M455,34 V66" fill="none" stroke="var(--accent)" stroke-width="3"/>
    <text x="455" y="24" text-anchor="middle" font-size="9.5" fill="var(--accent)">refused: IFD is off</text>
    <path d="M462,50 L528,84" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" stroke-dasharray="3 4"/>

    <text x="20" y="114" font-weight="bold">Fetch what Hydra built</text>
    <rect x="20" y="128" width="110" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="75" y="144" text-anchor="middle">multiverse</text>
    <rect x="160" y="128" width="110" height="24" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="215" y="144" text-anchor="middle">its store path</text>
    <rect x="300" y="128" width="110" height="24" rx="4" fill="none" stroke="var(--accent)" stroke-width="1.6"/>
    <text x="355" y="144" text-anchor="middle" fill="var(--accent)">substitute</text>
    <path d="M130,140 H158" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#pmdd-tip)"/>
    <path d="M270,140 H298" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#pmdd-tip)"/>
    <path d="M410,140 L528,107" fill="none" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#pmdd-tip)"/>

    <rect x="530" y="72" width="140" height="46" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.2"/>
    <text x="600" y="91" text-anchor="middle">yq in the store</text>
    <text x="600" y="107" text-anchor="middle">during evaluation</text>
  </g>
  <g fill="var(--accent)">
    <circle r="4.5"><animateMotion dur="6s" repeatCount="indefinite" keyPoints="0;1;1" keyTimes="0;0.6;1" calcMode="linear"><mpath href="#pmdd-front"/></animateMotion></circle>
    <circle r="4.5"><animateMotion dur="6s" repeatCount="indefinite" keyPoints="0;1;1" keyTimes="0;0.75;1" calcMode="linear"><mpath href="#pmdd-hole"/></animateMotion></circle>
  </g>
</svg>
</figure>

As long as you know the store paths of the inputs, and they are available from a binary cache, you can use them without triggering a build.

If we can skip the build and directly fetch the outputs we need, we have bypassed any import-from-derivation limitation.

[![The Patrick Star wallet meme in eight panels. Man Ray holds up a card: "Is this a store path?" Patrick: "Yup". "And a build made it?" "Yup". "So evaluation used a build's output?" "Makes sense to me". "Then it's import from derivation". Patrick: "It's not IFD".](/assets/images/pmdd_wallet_meme.png)](/assets/images/pmdd_wallet_meme.png)
{: style="--image-width: 20rem"}

Okay well that sounds great as long as you know the store paths of the inputs and they are available from a binary cache.

How feasible is it to always know the store paths of the inputs in advance?

Thankfully, we have access to the [nixpkgs-multiverse]({% post_url 2026-08-09-nixpkgs-multiverse-every-version-that-ever-existed %}), which indexes over 320,000 package versions, and for any package Hydra built, it includes the store path of the [fast-mode]({% post_url 2026-08-14-nixpkgs-multiverse-fast-mode %}) outputs.

> **Tip**
> You can browse the complete multiverse at [nixmultiverse.com](https://nixmultiverse.com).
> Anything that has a store path listed can be fetched directly from the binary cache and booted in [trynix.dev](https://trynix.dev) directly
> in the browser!
{: .alert .alert-tip }

```nix
let
  multiverse = import (builtins.fetchTarball "https://github.com/fzakaria/nixpkgs-multiverse/archive/00ce81a0c180258184aa804344bf4657e2f9d198.tar.gz") { system = "x86_64-linux"; };
in
"${multiverse.fast.versions.yq-go."4.54.1"}"
# => "/nix/store/d85m0f9bizhgn2cp3smldfg516wdiink-yq-go-4.54.1"
```

The multiverse makes the `appendContext` call for us: the string it returns already carries its store path as context.
{: .aside }

This makes our loophole considerably effective, as we can now reliably obtain the store paths of Hydra-built packages without having to evaluate Nixpkgs itself.

If anything is missing from the multiverse, you can always provide your own binary cache as well. Rewind for instance is not available in Nixpkgs, so for my demo, I fetched it from [Cachix](https://cachix.org/), with [rewindvm.cachix.org](https://rewindvm.cachix.org) added as a substituter.[^fetchclosure]

[^fetchclosure]: [`builtins.fetchClosure`](https://nix.dev/manual/nix/latest/language/builtins.html#builtins-fetchClosure) works similarly and you can set the cache for it but requires the `fetch-closure` experimental feature.

```nix
substitute = path: builtins.appendContext path { ${path}.path = true; };
rewind = substitute "/nix/store/bhbjxildxlnrl8c10mckcndj9z861k2l-rewind";
```

Okay so how does this all fit together?

The function below is the whole mechanism.

```nix
# common.nix
let
  multiverse = import (builtins.fetchTarball
    "https://github.com/fzakaria/nixpkgs-multiverse/archive/00ce81a0c180258184aa804344bf4657e2f9d198.tar.gz"
  ) { system = "x86_64-linux"; };
  tools = multiverse.fast;
  substitute = path: builtins.appendContext path { ${path}.path = true; };
  rewind = substitute "/nix/store/bhbjxildxlnrl8c10mckcndj9z861k2l-rewind";
  run = import ./rewind.nix {
    inherit rewind;
    shell = tools.versions.busybox."1.37.0";
    epoch = 1790985600;
  };
in
{ inherit tools run substitute; }
```

<details markdown="1">
<summary>Click to expand rewind.nix</summary>

```nix
# rewind.nix
{ rewind, shell, epoch, seed ? 0 }:
{ argv, env ? { } }:
let
  # The program runs under a shell inside the VM that prints its output as
  # a Nix string, because builtins.exec parses what it reads as Nix.
  quote = ''
    set -o pipefail
    printf '"'
    "$@" | ${shell}/bin/sed -e 's/[\\"$]/\\&/g'
    status=$?
    printf '"'
    exit $status
  '';
  guestArgv = [ "${shell}/bin/sh" "-c" quote "sh" ] ++ argv;

  # Every store path that a word of the command mentions goes into the VM,
  # with its closure. Nix already tracks which paths a string mentions.
  words = guestArgv ++ builtins.attrValues env;
  storePaths = builtins.attrNames (
    builtins.foldl' (paths: word: paths // builtins.getContext word) { } words
  );
in
builtins.exec (
  [ "${rewind}/bin/rewind" "run" "--epoch" (toString epoch) "--seed" (toString seed) ]
  ++ [ "--name" (baseNameOf (builtins.head argv)) ]
  ++ builtins.concatMap (path: [ "--store-path" path ]) storePaths
  ++ builtins.concatMap (name: [ "--env" "${name}=${env.${name}}" ]) (builtins.attrNames env)
  ++ [ "--" ]
  ++ guestArgv
)
```
</details>


We now can run programs during evaluation even with `--option allow-import-from-derivation false` set.

Wait... Why bother with the VM if `builtins.exec` already runs programs? Determinism!

Here is an example that dedups package names with a Python set and prints them.

```nix
# drift.nix
{ how }:
let
  inherit (import ./common.nix) tools run;
  python = tools.versions.python3."3.14.10";

  dedup = ''
    deps = " ".join({"requests", "numpy", "flask", "click", "attrs"})
  '';

  generated = {
    # builtins.exec on the host.
    host = builtins.exec [ "${python}/bin/python3" "-c" (dedup + "print(chr(34) + deps + chr(34))") ];

    # The same program in the VM.
    rewind = run { argv = [ "${python}/bin/python3" "-c" (dedup + "print(deps)") ]; };
  };
in
derivation {
  name = "app-env";
  system = "x86_64-linux";
  builder = "/bin/sh";
  deps = generated.${how};
}
```

Python randomizes string hashes for every process, so the set comes out in a different order each time.

```console
$ nix eval --option allow-import-from-derivation false \
           --option allow-unsafe-native-code-during-evaluation true \
           --raw --file drift.nix --argstr how host drvPath
/nix/store/3zy536q8m8gk695jqczfl8lgaxpx9drw-app-env.drv
$ nix eval --option allow-import-from-derivation false \
           --option allow-unsafe-native-code-during-evaluation true \
           --raw --file drift.nix --argstr how host drvPath
/nix/store/z0b2ln2l55cicnga4di8cz778bav295m-app-env.drv
```
{: data-mark="4,8"}


Nothing changed between those evaluations, but the derivation changed. As a result, everything downstream of it rebuilds. 💥

With Rewind the hash seed is deterministic, so the order is fixed.

```console
$ nix eval --option allow-import-from-derivation false \
           --option allow-unsafe-native-code-during-evaluation true \
           --raw --file drift.nix --argstr how rewind drvPath
/nix/store/0x0xww8rmh4k3y9srib31wfhs50fbgjy-app-env.drv
$ nix eval --option allow-import-from-derivation false \
           --option allow-unsafe-native-code-during-evaluation true \
           --raw --file drift.nix --argstr how rewind drvPath
/nix/store/0x0xww8rmh4k3y9srib31wfhs50fbgjy-app-env.drv
```
{: data-mark="4,8"}


Now that we have a safe way to avoid import-from-derivation but still run programs during evaluation, let's look at two simple examples where this can be useful.

[cabal2nix](https://github.com/nixos/cabal2nix) is used to generate Nix package definitions for arbitrary Haskell packages using import-from-derivation via [`callCabal2nix`](https://nixos.org/manual/nixpkgs/unstable/#haskell-cabal2nix), as a result it is **banned** in Nixpkgs.

```console
$ nix eval --option allow-import-from-derivation false \
           --option allow-unsafe-native-code-during-evaluation true \
           --file cabal.nix stock
error: cannot build '/nix/store/v2w8n75iva51ki2m6scxlb80hn4sy3sw-cabal2nix-demo.drv^out'
       during evaluation because the option 'allow-import-from-derivation' is disabled
```

We can then however pull `cabal2nix` from the [multiverse](https://nixmultiverse.com/?pkg=cabal2nix) and now we are free to run it during evaluation, with [Rewind](https://rewindvm.dev) to make it reproducible, without hitting the import-from-derivation restriction.

```nix
let
  inherit (import ./common.nix) tools run;
  pkgs = import <nixpkgs> { };
  cabal2nix = tools.versions.cabal2nix."2.21.3";

  callCabal2nix = src:
    let
      expression = run {
        argv = [ "${cabal2nix}/bin/cabal2nix" "${src}" ];
        env.HOME = "/tmp";
      };
    in
    pkgs.haskellPackages.callPackage (builtins.toFile "generated.nix" expression) { };
in
{
  stock = (pkgs.haskellPackages.callCabal2nix "demo" ./hsdemo { }).drvPath;
  rewind = (callCabal2nix ./hsdemo).drvPath;
}
```

```console
$ nix eval --option allow-import-from-derivation false \
           --option allow-unsafe-native-code-during-evaluation true \
           --file cabal.nix rewind
"/nix/store/r272k4jqi0f7lzkrk04q4l8dwjxb3n64-demo-0.1.0.0.drv"
```

Okay but that is a single derivation. What if we need to generate multiple derivations dynamically, based on the output of a program?

I want a poor man's dynamic derivation.

I previously wrote [MakeNix]({% post_url 2025-03-11-nix-dynamic-derivations-a-practical-application %}), a tool that uses `gcc -MM` to generate dependency information for C files and then produces Nix expressions based on that output. It was intended to be used with dynamic derivations.

We can accomplish the same thing without dynamic derivations and without import-from-derivation.

```nix
let
  inherit (import ../common.nix) tools run substitute;
  pkgs = import (fetchTarball "https://github.com/NixOS/nixpkgs/archive/5ef6c425980847c78a80d759abc476e941a9bf42.tar.gz") { };
  busybox = tools.versions.busybox."1.37.0";

  # MakeNix, built once and pushed to fzakaria.cachix.org.
  makenix = substitute "/nix/store/<hash>-makenix";

  # One VM run: `make deps` writes a .d file for each .c file with
  # gcc -MM, and makenix turns the .d files into a Nix expression.
  generated = run {
    argv = [ "${busybox}/bin/sh" "-c" ''
      cp -r ${./.} /tmp/project && cd /tmp/project
      make SHELL=${busybox}/bin/sh deps >&2
      makenix --root ${./.}
    '' ];
    env.PATH = "${makenix}/bin:${tools.latest.gcc}/bin:${tools.latest.gnumake}/bin:${busybox}/bin";
  };
in
import (builtins.toFile "derivation.nix" generated) { inherit pkgs; }
```

These are only two examples. The ideas are endless now that you can run programs _safely and deterministically_ during evaluation and use their output to drive the rest of the build.

What's the catch? This sounds too good to be true. Why am I even waiting for dynamic derivations if I can do this today?

Well technically, we still block the evaluator while the program runs. This means that if the program takes a long time to execute, the evaluation will be delayed accordingly. Dynamic derivations, on the other hand, move this work into the build graph, allowing the evaluator to continue without waiting for the program to finish.

All we did was sidestep the `allow-import-from-derivation` restriction by providing the store path upfront. 🙃

I also added a dependency onto [Rewind](https://rewindvm.dev), which requires KVM to be available and crucially `builtins.exec` requires the `allow-unsafe-native-code-during-evaluation` option to be enabled, so that the VM can execute programs during evaluation.

[![Bender from Futurama holding a cigar. Top text: "I'm going to build my own dynamic derivations". Bottom text: "with builtins.exec and a VM".](/assets/images/pmdd_bender_meme.png)](/assets/images/pmdd_bender_meme.png)
{: style="--image-width: 20rem"}

Right, now it seems like not much of a win considering you need to enable `allow-unsafe-native-code-during-evaluation` but here is my pitch:

This can be _a builtin_.

```nix
builtins.run {
  program = /nix/store/d85m0f9bizhgn2cp3smldfg516wdiink-yq-go-4.54.1/bin/yq;
  args = [ "--output-format=json" "." input ];
  epoch = 1790985600;
  seed = 0;
}
# => what the program printed
```

`builtins.exec` is marked unsafe because it breaks purity and determinism in Nix evaluations. A deterministic VM fixes that, and it operates as a pure function of its inputs.[^caching]

[^caching]: `builtins.exec` is uncacheable due to its non-deterministic nature but the new `builtins.run` can be cached.

That means `builtins.run` needs no allow flag and can be cached during evaluation.

Nix's magic has always been seeing the world as a pure function of its inputs. Sandboxing builds is what made that possible. This is the same idea, extended to programs that run during evaluation.

Dynamic derivations will bring us monadic serenity properly. Until they do, this is the poor man's version, and it works today.