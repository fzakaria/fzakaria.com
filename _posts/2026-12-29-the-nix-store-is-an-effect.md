---
layout: post
title: 'The Nix store is an effect'
date: 2026-12-29 10:00 -0800
excerpt_separator: <!--more-->
---

[Blood](https://blood-lang.org) is "cool". 🩸

Everyone is jumping on the bandwagon with its whimsical name, fast compile times, and effect-aware type system.
There has been a few packages already bringing Blood into the Nix ecosystem but no one seemed to have integrated it with the Nix store as an effect.

<!--more-->

What do I mean?

Effects are a way to track what a function does beyond returning a value, such as reading a file or making a network request.

My _simple_ brain 🧠 likes to think of them as a type of inversion of control: instead of a function silently doing whatever it wants, it declares what it needs and the caller provides it. This has the advantage of making dependencies explicit and easily switched or mocked for testing.

Most of the time effects are baked as a runtime library, meaning the compiler enforces the type at compile time, but the wiring of which resources are actually provided happens at runtime. Blood does this at compile time, which gives it crazy superpowers by folding away code paths, inlining functions, and eliminating unused dependencies before the program even runs.

The ability to do this at compile time with an ecosystem like Nix, where store paths are immutable and well-defined, opens up the possibility of tracking and enforcing effects with unprecedented precision.

Confused?

Let's use this example: a `vampire` reports the blood type of its `victim`, and the victim lives in its own store path.

```console
$ cat /nix/store/mq89905y…-victim/blood.txt
O negative

$ ./vampire
O negative
```

A typical C function that reads the file looks like this.

```c
const char *drink(void);
```

Without effects, the function signature tells us nothing about what resources it uses. We have to run it and observe its behavior to figure out what it touches.


An effect system puts the ambient inputs of a function, `std.sys.Fs`, in its type. 

```blood
fn drink() -> str
  needs { std.sys.Fs }
  fails { std.sys.IoError, std.Malformed } {
    std.sys.Fs.read_text("/nix/store/mq89905y…-victim/blood.txt")?
}
```

`std.sys.Fs` is the effect representing access to the filesystem. That is a great start but it is too coarse-grained for reasoning about Nix store paths specifically. `Fs` is the whole mutable filesystem. ☹️

We can create a finer-grained effect, `Store`, that represents access to the immutable Nix store.

`Store` can read, and only under `/nix/store`.

You can even create more finer-grained effects for specific store paths or complete closures of the store.
{: .aside }

```blood
const STORE_PREFIX: str = "/nix/store/"

@derive(Show)
pub struct NotInStore { path: str }

/// Read-only access to files that live in the Nix store.
pub service Store {
    fn read_text(path: str) -> str fails { NotInStore, std.sys.IoError, std.Malformed };
}

/// The live layer forwards to the host filesystem and refuses every path outside the store.
pub layer Store.Live: Store needs { std.sys.Fs } {
    fn read_text(path: str) -> str fails { NotInStore, std.sys.IoError, std.Malformed } {
        if !path.starts_with(STORE_PREFIX) { fail NotInStore { path: path.clone() } }
        std.sys.Fs.read_text(path)?
    }
}

pub fn drink() -> str needs { Store } fails { NotInStore, std.sys.IoError, std.Malformed } {
    Store.read_text("/nix/store/mq89905y…-victim/blood.txt")?
}
```

Why do this? What does this specificity buy us?

The _simple_ and most-obvious is that the type system will reject any attempt to read outside the store when only `Store` is needed.

```blood
pub fn trespass() -> str needs { Store } fails { NotInStore, std.sys.IoError, std.Malformed } {
    std.sys.Fs.read_text("/etc/hostname")?
}
```

```console
$ blood check
[check] rejected service_wiring: this call needs `std.sys.Fs`, which the
enclosing definition does not hold — write `needs { std.sys.Fs }` on it, or
provide it at the root (vampire.trespass) at main.blood:46:5 (expr 1)
error: 1 definition(s) refused
```
 
The more ambitious-wins and what Blood could enable is compile-time evaluation of functions that need only the store, eliminating the need to actually perform IO at runtime for those reads.

Compile-time exeuction of `std.sys.Fs.read_text` would not make sense generally at compile time but in the Nix ecosystem we are embraced by the warm immutability and determinism of the store. 🫂

```blood
// NOTE: Blood cannot do this today...yet!
const BLOOD: str = comptime provide { Store.Live } { drink() }
```

This is the exact type of ideas behind [purpose built software for Nix]({% post_url 2026-12-04-software-purpose-built-for-nix %}) that I get excited about.

Handing the store as a capability to programs is a super-power we continue to under-utilize. The promise of immutability that is promised by Nix needs to be more fully realized in the way programs interact with their inputs.
 
I'm optimistic for Blood. [Kit Langton](https://x.com/kitlangton) has been vocal in advocating the need for languages to move quickly to adopt emerging properties and capabilities. It is a perfect breeding ground for ideas that leverage the unique characteristics of the Nix ecosystem and the immutability of its store.