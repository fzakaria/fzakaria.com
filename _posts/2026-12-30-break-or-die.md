---
layout: post
title: 'Break or die'
date: 2026-12-30 10:00 -0800
excerpt_separator: <!--more-->
---

I cannot stop thinking about an idea: backwards compatibility is no longer a prized virtue in programming languages.

<!--more-->

Everyone is excited about [Blood](https://github.com/anomalyco/blood), a new programming language by [Kit Langton](https://kitlangton.com/).
Beyond all the interesting new ideas, such as compile-time effects, within the language I am more excited by a language whose current author has expressed a willingness to _change anything and everything_ in the language as new insights and capabilities emerge.

Heresy? Or perhaps the future of programming languages.

Compatibility was once a cornerstone of language design, despite the immense burden.

The economics were such that upgrading codebases without breaking existing functionality was paramount, even if it meant significant constraints on language evolution. Case in point: Python 3.0 came out in December 2008 and Python 2 was not retired until January 2020, a span of over a decade.

Clearly this has all changed.

Companies such as [Shopify](https://shopify.engineering/rust) and [Anthropic](https://www.anthropic.com/research/migrating-api-to-rust) have publicly embraced Rust, citing how fast they were able to migrate existing codebases without breaking functionality while achieving improved performance and safety guarantees.

In both cited cases, the codebases were written in dynamic languages: Ruby for Shopify and Python for Anthropic. If Rust can provide a smooth and fast migration path for such codebases, it suggests that subsequent migrations from Rust, which enforces a simpler surface area on account of the strict type system and explicit memory management, could happen even faster and with fewer obstacles.

Many seem to think that Rust is the end-state. Why would we ever need to move beyond it? What future languages could possibly offer that Rust does not?

Rustaceans celebrate their [Stability as a Deliverable](https://blog.rust-lang.org/2014/10/30/Stability.html), emphasizing the importance of not breaking existing code, as one of the primary reasons for the willingness of companies and developers to adopt Rust.

This emphasis on stability will be the death knell for Rust.


<figure>
<svg class="bod-pit" viewBox="0 64 680 256" role="img"
     style="display:block;margin-inline:auto;max-width:42rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="An animated drawing of a mammoth sinking into a tar pit labelled backwards compatibility. The mammoth holds a flag that reads v1.0 above its head. A sign reading #[deprecated] is stuck in the tar beside the mammoth. Behind the pit, three small animals run past on solid ground, each under a release named for a date: 2026.12.28, 2026.12.29 and 2026.12.30.">
  <style>
    .bod-pit .bod-still { display: none }
    @media (prefers-reduced-motion: reduce) {
      .bod-pit .bod-move { display: none }
      .bod-pit .bod-still { display: inline }
    }
  </style>
  <defs>
    <!-- Everything below the tar surface is hidden, so the mammoth sinks rather than slides. -->
    <clipPath id="bod-above-tar"><rect x="0" y="0" width="680" height="247"/></clipPath>
    <path id="bod-track" d="M-70,198 H750"/>
    <!-- The mammoth, drawn standing with its feet well below the tar surface at y=247. -->
    <g id="bod-mammoth" stroke-linejoin="round" stroke-linecap="round">
      <line x1="351" y1="150" x2="351" y2="84" stroke="var(--ink, #1a1815)" stroke-width="2"/>
      <rect x="351" y="84" width="52" height="24" rx="2" fill="var(--accent, #9e3413)"/>
      <text x="377" y="101" text-anchor="middle" font-size="13" font-weight="700" fill="var(--paper, #f5f2ec)">v1.0</text>
      <path d="M118,420 C100,205 126,140 190,133 C214,131 222,112 250,108 C286,103 308,128 305,158 C318,188 356,192 358,152 L344,148 C343,172 326,176 301,188 C292,212 290,300 294,420 Z"
            fill="var(--paper-raised, #ebe6da)" stroke="var(--ink, #1a1815)" stroke-width="2.5"/>
      <path d="M244,136 C231,147 235,171 252,174 C263,161 259,142 244,136 Z"
            fill="var(--paper, #f5f2ec)" stroke="var(--ink, #1a1815)" stroke-width="2"/>
      <path d="M297,186 C316,226 360,220 368,190" fill="none" stroke="var(--ink, #1a1815)" stroke-width="8"/>
      <path d="M297,186 C316,226 360,220 368,190" fill="none" stroke="var(--paper, #f5f2ec)" stroke-width="4.5"/>
      <circle cx="281" cy="143" r="3.2" fill="var(--ink, #1a1815)"/>
      <path d="M272,133 l14,-4" fill="none" stroke="var(--ink, #1a1815)" stroke-width="2"/>
      <g fill="none" stroke="var(--ink-faint, #6f685b)" stroke-width="1.6">
        <path d="M150,160 l-7,13 M168,148 l-6,14 M190,146 l-4,15 M214,138 l-3,14 M236,120 l-8,11 M258,112 l-5,-10 M270,110 l1,-11"/>
        <path d="M140,200 l-5,14 M162,196 l-4,15 M188,198 l-3,15 M214,200 l-2,15 M150,226 l-3,13 M178,228 l-2,13 M206,230 l-1,13 M236,214 l-1,14"/>
      </g>
    </g>
    <!-- One runner: a small animal with two scissoring legs and its release date overhead. -->
    <g id="bod-runner" stroke-linecap="round">
      <ellipse cx="0" cy="-12" rx="11" ry="7" fill="var(--accent, #9e3413)"/>
      <circle cx="12" cy="-18" r="5" fill="var(--accent, #9e3413)"/>
      <path d="M-10,-14 q-8,-6 -12,2" fill="none" stroke="var(--accent, #9e3413)" stroke-width="2"/>
      <circle cx="14" cy="-19" r="1.1" fill="var(--paper, #f5f2ec)"/>
    </g>
  </defs>
  <!-- Solid ground behind the pit. -->
  <path d="M0,198 H680" stroke="var(--rule-strong, #c2b9a6)" stroke-width="1.5"/>
  <g fill="none" stroke="var(--rule-strong, #c2b9a6)" stroke-width="1.5" stroke-linecap="round">
    <path d="M452,198 q4,-12 8,0 M462,198 q3,-8 7,0 M604,198 q4,-12 8,0 M36,198 q3,-9 7,0"/>
  </g>
  <!-- The runners pass behind the mammoth. -->
  <g class="bod-move" font-size="11" fill="var(--ink, #1a1815)">
    <g>
      <animateMotion dur="5.4s" repeatCount="indefinite"><mpath href="#bod-track"/></animateMotion>
      <use href="#bod-runner"/>
      <line x1="-4" y1="-7" x2="-4" y2="0" stroke="var(--accent, #9e3413)" stroke-width="2" stroke-linecap="round"><animateTransform attributeName="transform" type="rotate" values="-35 -4 -7;35 -4 -7;-35 -4 -7" dur="0.32s" repeatCount="indefinite"/></line>
      <line x1="5" y1="-7" x2="5" y2="0" stroke="var(--accent, #9e3413)" stroke-width="2" stroke-linecap="round"><animateTransform attributeName="transform" type="rotate" values="35 5 -7;-35 5 -7;35 5 -7" dur="0.32s" repeatCount="indefinite"/></line>
      <text x="0" y="-32" text-anchor="middle">2026.12.28</text>
    </g>
    <g>
      <animateMotion dur="5.4s" begin="-1.8s" repeatCount="indefinite"><mpath href="#bod-track"/></animateMotion>
      <use href="#bod-runner"/>
      <line x1="-4" y1="-7" x2="-4" y2="0" stroke="var(--accent, #9e3413)" stroke-width="2" stroke-linecap="round"><animateTransform attributeName="transform" type="rotate" values="35 -4 -7;-35 -4 -7;35 -4 -7" dur="0.32s" repeatCount="indefinite"/></line>
      <line x1="5" y1="-7" x2="5" y2="0" stroke="var(--accent, #9e3413)" stroke-width="2" stroke-linecap="round"><animateTransform attributeName="transform" type="rotate" values="-35 5 -7;35 5 -7;-35 5 -7" dur="0.32s" repeatCount="indefinite"/></line>
      <text x="0" y="-32" text-anchor="middle">2026.12.29</text>
    </g>
    <g>
      <animateMotion dur="5.4s" begin="-3.6s" repeatCount="indefinite"><mpath href="#bod-track"/></animateMotion>
      <use href="#bod-runner"/>
      <line x1="-4" y1="-7" x2="-4" y2="0" stroke="var(--accent, #9e3413)" stroke-width="2" stroke-linecap="round"><animateTransform attributeName="transform" type="rotate" values="-35 -4 -7;35 -4 -7;-35 -4 -7" dur="0.32s" repeatCount="indefinite"/></line>
      <line x1="5" y1="-7" x2="5" y2="0" stroke="var(--accent, #9e3413)" stroke-width="2" stroke-linecap="round"><animateTransform attributeName="transform" type="rotate" values="35 5 -7;-35 5 -7;35 5 -7" dur="0.32s" repeatCount="indefinite"/></line>
      <text x="0" y="-32" text-anchor="middle">2026.12.30</text>
    </g>
  </g>
  <!-- Readers who asked for no motion get the runners standing still, clear of the mammoth. -->
  <g class="bod-still" font-size="11" fill="var(--ink, #1a1815)">
    <g transform="translate(440,198)"><use href="#bod-runner"/><path d="M-4,-7 l-3,7 M5,-7 l3,7" stroke="var(--accent, #9e3413)" stroke-width="2" stroke-linecap="round"/><text x="0" y="-32" text-anchor="middle">2026.12.28</text></g>
    <g transform="translate(530,198)"><use href="#bod-runner"/><path d="M-4,-7 l3,7 M5,-7 l-3,7" stroke="var(--accent, #9e3413)" stroke-width="2" stroke-linecap="round"/><text x="0" y="-32" text-anchor="middle">2026.12.29</text></g>
    <g transform="translate(620,198)"><use href="#bod-runner"/><path d="M-4,-7 l-3,7 M5,-7 l3,7" stroke="var(--accent, #9e3413)" stroke-width="2" stroke-linecap="round"/><text x="0" y="-32" text-anchor="middle">2026.12.30</text></g>
  </g>
  <!-- The tar pit. The fill is fixed so the tar stays dark in both themes. -->
  <ellipse cx="215" cy="247" rx="196" ry="36" fill="#2b211b" stroke="var(--ink-faint, #6f685b)" stroke-width="1.5"/>
  <!-- A sign that went in before the mammoth did. -->
  <g clip-path="url(#bod-above-tar)">
    <g transform="rotate(-14 86 247)">
      <line x1="86" y1="262" x2="86" y2="214" stroke="var(--ink, #1a1815)" stroke-width="2.5"/>
      <rect x="38" y="196" width="96" height="22" rx="2" fill="var(--paper, #f5f2ec)" stroke="var(--ink, #1a1815)" stroke-width="1.5"/>
      <text x="86" y="211" text-anchor="middle" font-size="10.5" fill="var(--ink, #1a1815)">#[deprecated]</text>
    </g>
  </g>
  <ellipse cx="90" cy="248" rx="13" ry="3" fill="none" stroke="#8a7566" stroke-width="1.2"/>
  <!-- The mammoth sinks for most of the loop, goes under, and the next one walks in. -->
  <g clip-path="url(#bod-above-tar)">
    <g class="bod-move">
      <animateTransform attributeName="transform" type="translate" dur="16s" repeatCount="indefinite"
                        values="0 0;0 96;0 96;0 0;0 0" keyTimes="0;0.84;0.93;0.94;1"/>
      <animate attributeName="opacity" dur="16s" repeatCount="indefinite"
               values="1;1;0;0;1" keyTimes="0;0.88;0.92;0.95;1"/>
      <use href="#bod-mammoth"/>
    </g>
    <g class="bod-still" transform="translate(0 40)"><use href="#bod-mammoth"/></g>
  </g>
  <!-- Ripples where the mammoth meets the tar, and bubbles from whatever went in earlier. -->
  <g fill="none" stroke="#8a7566" stroke-width="1.3">
    <ellipse cx="208" cy="248" rx="104" ry="9"/>
    <ellipse class="bod-move" cx="208" cy="248" rx="104" ry="9">
      <animate attributeName="rx" dur="4s" repeatCount="indefinite" values="104;150"/>
      <animate attributeName="ry" dur="4s" repeatCount="indefinite" values="9;20"/>
      <animate attributeName="opacity" dur="4s" repeatCount="indefinite" values="0.9;0"/>
    </ellipse>
  </g>
  <g class="bod-move" fill="none" stroke="#b9a493" stroke-width="1.3">
    <circle cx="346" cy="262" r="0"><animate attributeName="r" dur="3.1s" repeatCount="indefinite" values="0;6;7" keyTimes="0;0.8;1"/><animate attributeName="opacity" dur="3.1s" repeatCount="indefinite" values="1;1;0" keyTimes="0;0.8;1"/></circle>
    <circle cx="372" cy="250" r="0"><animate attributeName="r" dur="2.3s" begin="-1s" repeatCount="indefinite" values="0;4;5" keyTimes="0;0.8;1"/><animate attributeName="opacity" dur="2.3s" begin="-1s" repeatCount="indefinite" values="1;1;0" keyTimes="0;0.8;1"/></circle>
    <circle cx="60" cy="262" r="0"><animate attributeName="r" dur="3.7s" begin="-2s" repeatCount="indefinite" values="0;5;6" keyTimes="0;0.8;1"/><animate attributeName="opacity" dur="3.7s" begin="-2s" repeatCount="indefinite" values="1;1;0" keyTimes="0;0.8;1"/></circle>
  </g>
  <text x="215" y="306" text-anchor="middle" font-size="12" fill="var(--ink-muted, #565046)">backwards compatibility tarpit</text>
</svg>
</figure>

Languages have become a commodity. 

With the aid of AI, any language can adopt any feature from any other language. With that in mind, what is the only differentiating factor left for a language to compete on?

The willingness to change.

I have always argued that [semantic versioning is a lie]({% post_url 2024-07-02-reproducibility-in-disguise %}). Not only was it a poor predictor of breakage, [Hyrum's law](https://www.hyrumslaw.com/) effectively guarantees it.

Living at HEAD was always the only viable strategy for libraries and now it is becoming the only viable strategy for languages themselves.

> **Aside**
> Releases are still useful in communicating a polished moment in time.
> [CalVer](https://calver.org/) was ahead of the curve here.
{: .alert .alert-note }

The last pillar many language-diehards cling to is the ecosystem and its network effects.

This has always been a falsehood. Language ecosystems, much like any other community-driven project, follow the [1% rule](https://en.wikipedia.org/wiki/1%25_rule): they are not built by the masses, but by an incredibly small group of dedicated contributors.

> **Aside**
> I have experienced this firsthand within companies such as Amazon, Google and Meta. An incredibly small group of engineers ($$N < 10$$) drives the adoption and maintenance of language ecosystems internally.
{: .alert .alert-note }

AI has only amplified this effect and made it even easier to bootstrap the necessary ecosystem.

Eight days after Blood's launch, the ecosystem was already thriving with 27,677 stars and 1,341 forks, and GitHub lists [1,977 repositories](https://github.com/topics/blood-lang) under the `blood-lang` topic.
{: .aside }

Products, libraries and now languages must be willing to break and evolve continuously. I see this as an exciting opportunity for rapid innovation.
Users will be expected to adapt continuously, leveraging AI and automation to keep up with the rapid pace of change.

What is the end-state for programming languages in this new paradigm? I'm not sure but for now be open to continuous change and evolution.

Break or die.
