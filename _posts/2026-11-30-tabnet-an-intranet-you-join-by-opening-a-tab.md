---
layout: post
title: 'tabnet: an intranet you join by opening a tab'
date: 2026-11-30 08:00 -0800
excerpt_separator: <!--more-->
---

> **tl;dr** [tabnet](https://github.com/fzakaria/tabnet) is a private network
> you join by opening a browser tab and leave by closing it. You sign in once
> at the door, and after that every tab on the network knows who you are.
> Try it at [tabnet.exe.xyz](https://tabnet.exe.xyz).

I remember reading the post on [The New Internet](https://tailscale.com/blog/new-internet)
by [Avery Pennarun](https://apenwarr.ca/) co-founder and CEO of Tailscale and thinking
please bring this idea to fruition. 

<!--more-->


> **Aside**
> Tailscale is hands-down one of the few products I have used and immediately
> felt like the experience was incredibly polished.[^exe]
{: .alert .alert-note}

[^exe]: [David Crawshaw](https://crawshaw.io/), co-founder and ex-CTO of Tailscale seems to have brought that polish and beauty to [exe.dev](https://exe.dev).

I loved the idea of bringing back LAN-style networking to the broader internet but I always
wondered why it had to be so small and fragmented.

As the _old Internet_ has become incredibly commoditized, the appeal of a new Internet
built upon its ashes appeals to me greatly.

The increase of either paid _shills_ or AI-generated content has given a lot of credibility
to the [Dead Internet Theory](https://en.wikipedia.org/wiki/Dead_Internet_theory), priming
us for the rebirth of a more authentic, user-driven internet.

I am ready. Let me in and connect to this new network.

We must make one sacrifice however to join this new network: our privacy at the door.

I appreciate, use and acknowledge the usefulness of anonymous browsing and communication,
but I am willing to trade that for the benefits of a more connected and user-driven network.

The beauty of having two Internets is that I can always go back to the original when I want
to submerge myself in [4chan](https://www.4chan.org/)-style discussions and content.

What if going back were as easy as closing a tab?

Every overlay network, Tailscale included, I have used wants to be installed: a client, a daemon,
or an app on my phone. It's also pretty coarse generally, making my whole machine part of the network.

Where is the new Internet that was promised? You can join and create small [tailnets](https://tailscale.com/docs/concepts/what-is-tailscale)
but you must be invited and it is a closed ecosystem by design.

Here is my vision for such a network: a single, overlay network that anyone can
join by proving who they are at the door. 

In such a network, services would never need to implement their own authentication mechanisms.
You have already logged in at the front door.

I built [https://tabnet.exe.xyz/](https://tabnet.exe.xyz/) a proof-of-concept for this idea.

In tabnet the tab is the member. Open the page, sign in, and that one tab is
on the network. Close it and you are off, and everything you were serving goes
with you. The old Internet is one tab away.[^ephemeral]

[^ephemeral]: There is no need for it to be ephemeral but the current design emphasizes the temporary nature of each tab's presence on the network.

[![The sign-in page of tabnet. Under the heading "Sign in to join" are two buttons, "Sign in with GitHub" and "Sign in with exe.dev", each with a line under it saying what the other members will see: a GitHub username, or an email address.](/assets/images/tabnet-door.webp)](/assets/images/tabnet-door.webp)
{: style="--image-width: 30rem"}

The site leverages Tailscale's client compiled to WebAssembly to
create a temporary network interface within the browser.

A few seconds after signing in, the tab has an address on the network
and can communicate with other tabs.

**Nothing is installed, and closing the tab leaves the network.**[^account]

[^account]: There is no account table, session, or token; the network presence is tied to the tab itself.

<video autoplay loop muted playsinline width="1286" height="720">
  <source src="/assets/images/tabnet-demo.mp4" type="video/mp4">
  <a href="/assets/images/tabnet-demo.mp4">Screencast: two browser tabs side by side, signed in as alice and as bob. Bob clicks alice's name and her page loads, reading "Hello bob". Each sends the other a chat message. Bob offers alice a file and it arrives when she accepts. Each draws a line on a shared board and both lines show in both tabs.</a>
</video>


The design is fairly simple and not perhaps not overwhelmingly novel but I have not seen it used in this way before.

I am running a small [Headscale](https://headscale.net) instance on [exe.dev](https://exe.dev) to manage the [Wireguard](https://www.wireguard.com) network: hand-out keys to the tabs as they join.

<figure>
<svg viewBox="0 0 720 300" role="img" style="display:block;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Two browser tabs on the left, alice's and bob's, each holding the page and Tailscale's client. Each connects over HTTPS and two WebSockets to one box on the right, tabnet.exe.xyz, which holds four parts: the door, the page and the client, the relay, and headscale. A dashed line runs from alice's tab through the relay to bob's tab, labelled as WireGuard, sealed end to end.">
  <rect x="8" y="30" width="196" height="92" rx="8" fill="none" stroke="var(--ink)" stroke-width="1.5"/>
  <text x="22" y="56" font-size="14" fill="var(--ink)">alice's tab</text>
  <text x="22" y="80" font-size="12" fill="var(--ink-muted)">the page and its apps</text>
  <text x="22" y="100" font-size="12" fill="var(--ink-muted)">Tailscale's client, wasm</text>

  <rect x="8" y="178" width="196" height="92" rx="8" fill="none" stroke="var(--ink)" stroke-width="1.5"/>
  <text x="22" y="204" font-size="14" fill="var(--ink)">bob's tab</text>
  <text x="22" y="228" font-size="12" fill="var(--ink-muted)">the page and its apps</text>
  <text x="22" y="248" font-size="12" fill="var(--ink-muted)">Tailscale's client, wasm</text>

  <rect x="436" y="8" width="276" height="284" rx="8" fill="none" stroke="var(--ink)" stroke-width="1.5"/>
  <text x="450" y="32" font-size="14" fill="var(--ink)">tabnet.exe.xyz</text>
  <rect x="450" y="46" width="248" height="36" rx="6" fill="none" stroke="var(--ink-muted)" stroke-width="1.2"/>
  <text x="462" y="69" font-size="12" fill="var(--ink)">the door: GitHub, exe.dev</text>
  <rect x="450" y="92" width="248" height="36" rx="6" fill="none" stroke="var(--ink-muted)" stroke-width="1.2"/>
  <text x="462" y="115" font-size="12" fill="var(--ink)">the page and the client</text>
  <rect x="450" y="138" width="248" height="36" rx="6" fill="none" stroke="var(--accent)" stroke-width="2"/>
  <text x="462" y="161" font-size="12" fill="var(--accent)">relay: carries the packets</text>
  <rect x="450" y="184" width="248" height="36" rx="6" fill="none" stroke="var(--ink-muted)" stroke-width="1.2"/>
  <text x="462" y="207" font-size="12" fill="var(--ink)">headscale: who is here</text>
  <text x="450" y="250" font-size="11" fill="var(--ink-muted)">one machine, one HTTPS port</text>
  <text x="450" y="268" font-size="11" fill="var(--ink-muted)">2 CPUs on exe.dev</text>

  <line x1="204" y1="50" x2="436" y2="50" stroke="var(--ink-muted)" stroke-width="1.5"/>
  <text x="320" y="42" text-anchor="middle" font-size="11" fill="var(--ink-muted)">HTTPS and two WebSockets</text>
  <line x1="204" y1="252" x2="436" y2="252" stroke="var(--ink-muted)" stroke-width="1.5"/>
  <text x="320" y="270" text-anchor="middle" font-size="11" fill="var(--ink-muted)">HTTPS and two WebSockets</text>

  <polyline points="204,100 450,156 204,212" fill="none" stroke="var(--accent)" stroke-width="2" stroke-dasharray="6 4"/>
  <text x="214" y="150" font-size="11" fill="var(--accent)">alice to bob: WireGuard,</text>
  <text x="214" y="166" font-size="11" fill="var(--accent)">sealed end to end</text>
</svg>
<figcaption>Everything a tab talks to is behind one address. The relay forwards packets it cannot read.</figcaption>
</figure>

In order to facilitate communication between tabs, the server is also acting as a relay for the packets,
forwarding them between tabs that cannot connect directly due to browser limitations.[^udp]
The relay is Tailscale's DERP server and the information proxied is encrypted end-to-end.

[^udp]: Browsers do not expose UDP to web pages, which is why the relay is necessary.

> **Aside**
> The tabs are assigned IPv4 address from `100.64.0.0/10` which limits the number of tabs that can be on the network simultaneously to about 4 million.
> Each tab also gets an IPv6 address from a /48, so a v6-only network removes this limitation.
{: .alert .alert-note}

If you are interested in the source code, you can find it on [GitHub](https://github.com/fzakaria/tabnet).

Is this proof-of-concept useful?

It definitely has some warts. Although the premise of authentication at the front-door is appealing,
the current implementation puts a lot of trust onto the coordination server as it can give
out false identities.[^lock]

[^lock]: I believe [Tailnet Lock](https://tailscale.com/kb/1111/tailnet-lock/) is the mechanism Tailscale uses to prevent this, where existing nodes sign new ones.

But don't let simple warts overshadow potential usefulness of the concept, and _fun_.
LAN parties were fun. We are still allowed to have fun.

Imagine the usefulness of this for ephemeral gatherings, where participants can quickly join a
private network without any setup, share files, and communicate securely, all through their browser tabs.

I'm keen to see what other creative uses people come up with for this concept.

Check it out at [tabnet.exe.xyz](https://tabnet.exe.xyz). Try out the demo apps included and _have fun_.
