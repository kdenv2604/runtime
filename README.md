# .NET 10.0.16 ports

This fork's `main` is the stable .NET **10.0.16** source line for our FreeBSD and Linux ports. Keep runtime work on supported, published .NET 10 releases and their servicing fixes. The former .NET 12 alpha `main` is preserved in [`archive/main-dotnet12-20261229`](https://github.com/kdenv2604/runtime/tree/archive/main-dotnet12-20261229).

- [FreeBSD amd64, ARM64 and i386 sources and build records](eng/freebsd/README.md).
- [FreeBSD PowerPC64LE source recipes and provenance](eng/freebsd/powerpc64le/README.md).
- [Published FreeBSD 10.0.16 artifacts](https://github.com/kdenv2604/runtime/releases/tag/freebsd-v10.0.16).
- [Published Linux PowerPC64LE artifacts](https://github.com/kdenv2604/runtime/releases/tag/linux-ppc64le-10.0.16).

PowerPC64LE validation is currently **QEMU-only**. Physical IBM POWER validation remains pending. Preserve the `QEMU` labels on these artifacts and reports. Little-endian changes stay in this fork until the owner explicitly authorizes upstream proposals.

## Integrated source inputs

The stable source tree starts at `efd51881c251d18dfed53f5370d65f0a2e468ea8`, including the FreeBSD ports and their release provenance. It also incorporates:

- The accepted FreeBSD inotify configuration from `07fb9234a0cc77f8526c5d76c89630e5f8378f87`.
- The Mono PowerPC conversions and handler-stack fixes, with regression tests, from `72a8a42daf48641706d57a83cb7c1b6f5e2eb8fe`.
- The console-test scene lifecycle from Microsoft [#136566](https://github.com/dotnet/runtime/pull/136566), plus its CMake application deployment minimum of 15.0, for Xcode 27 test runs.

The Mono conversion and handler fixes are applied to the source files in `main`; their historical patch files in the release recipes remain as provenance for older build revisions.

## Apple harness validation

On Apple M4 with macOS/Xcode 27.3, the same .NET 10.x test harness and unchanged runtime binaries passed `System.Runtime.Tests`:

| Target | Passed | Failed | Skipped |
| --- | ---: | ---: | ---: |
| Mac Catalyst ARM64 | 66,860 | 0 | 84 |
| tvOS 27.3 Simulator ARM64 | 66,687 | 0 | 106 |

These results are from source `c90d850517c4cab0fba0a1c382c85572974d355f` with the local Apple wrapper backport. The source tree before that wrapper change equals `62b784d70a495062cbcde02c6c7b2bc75f094e80`. The results cover the CI smoke selection (`System.Runtime.Tests`), with the stock test exclusions. Simulator testing does not establish physical Apple TV or PowerPC hardware validation. No new distribution release was created by this source consolidation.

---

## Upstream project information

# .NET Runtime

[![Build Status](https://dev.azure.com/dnceng-public/public/_apis/build/status/dotnet/runtime/runtime?branchName=main)](https://dev.azure.com/dnceng-public/public/_build/latest?definitionId=129&branchName=main)
[![Help Wanted](https://img.shields.io/github/issues/dotnet/runtime/help%20wanted?style=flat-square&color=%232EA043&label=help%20wanted)](https://github.com/dotnet/runtime/labels/help%20wanted)
[![Good First Issue](https://img.shields.io/github/issues/dotnet/runtime/good%20first%20issue?style=flat-square&color=%232EA043&label=good%20first%20issue)](https://github.com/dotnet/runtime/labels/good%20first%20issue)
[![Discord](https://img.shields.io/discord/732297728826277939?style=flat-square&label=Discord&logo=discord&logoColor=white&color=7289DA)](https://aka.ms/dotnet-discord)

* [What is .NET?](#what-is-net)
* [How can I contribute?](#how-can-i-contribute)
* [Reporting security issues and security bugs](#reporting-security-issues-and-security-bugs)
* [Filing issues](#filing-issues)
* [Useful Links](#useful-links)
* [.NET Foundation](#net-foundation)
* [License](#license)

This repo contains the code to build the .NET runtime, libraries and shared host (`dotnet`) installers for
all supported platforms, as well as the sources to .NET runtime and libraries.

## What is .NET?

Official Starting Page: <https://dotnet.microsoft.com>

* [How to use .NET](https://learn.microsoft.com/dotnet/core/get-started) (with VS, VS Code, command-line CLI)
  * [Install official releases](https://dotnet.microsoft.com/download)
  * [Documentation](https://learn.microsoft.com/dotnet/core) (Get Started, Tutorials, Porting from .NET Framework, API reference, ...)
    * [Deploying apps](https://learn.microsoft.com/dotnet/core/deploying)
* [Support](https://github.com/dotnet/core/blob/main/support.md) (Releases, OS Versions, ...)
* [Roadmap](https://github.com/dotnet/core/blob/main/roadmap.md)

## How can I contribute?

We welcome contributions! Many people all over the world have helped make this project better.

* [Contributing](CONTRIBUTING.md) explains what kinds of contributions we welcome
* [Workflow Instructions](docs/workflow/README.md) explains how to build and test
* [Dogfooding .NET](docs/project/dogfooding.md) explains how to get nightly builds of the runtime and its libraries to test them in your own projects.

## Reporting security issues and security bugs

Security issues and bugs should be reported privately, via email, to the Microsoft Security Response Center (MSRC) <secure@microsoft.com>. You should receive a response within 24 hours. If for some reason you do not, please follow up via email to ensure we received your original message. Further information, including the MSRC PGP key, can be found in the [Security TechCenter](https://www.microsoft.com/msrc/faqs-report-an-issue). You can also find these instructions in this repo's [Security doc](SECURITY.md).

Also see info about related [Microsoft .NET Bounty Program](https://www.microsoft.com/msrc/bounty-dot-net-core).

## Filing issues

This repo should contain issues that are tied to the runtime, the class libraries and frameworks, the installation of the `dotnet` binary (sometimes known as the `muxer`) and the installation of the .NET runtime and libraries.

For other issues, please file them to their appropriate sibling repos. We have links to many of them on [our new issue page](https://github.com/dotnet/runtime/issues/new/choose).

## Useful Links

* [.NET source index](https://source.dot.net) / [.NET Framework source index](https://referencesource.microsoft.com)
* [API Reference docs](https://learn.microsoft.com/dotnet/api)
* [.NET API Catalog](https://apisof.net) (incl. APIs from daily builds and API usage info)
* [API docs writing guidelines](https://github.com/dotnet/dotnet-api-docs/wiki) - useful when writing /// comments
* [.NET Discord Server](https://aka.ms/dotnet-discord) - a place to discuss the development of .NET and its ecosystem

## .NET Foundation

.NET Runtime is a [.NET Foundation](https://www.dotnetfoundation.org/projects) project.

There are many .NET related projects on GitHub.

* [.NET home repo](https://github.com/Microsoft/dotnet) - links to 100s of .NET projects, from Microsoft and the community.
* [ASP.NET Core home](https://learn.microsoft.com/aspnet/core) - the best place to start learning about ASP.NET Core.

This project has adopted the code of conduct defined by the [Contributor Covenant](https://contributor-covenant.org) to clarify expected behavior in our community. For more information, see the [.NET Foundation Code of Conduct](https://www.dotnetfoundation.org/code-of-conduct).

General .NET OSS discussions: [.NET Foundation Discussions](https://github.com/dotnet-foundation/Home/discussions)

## License

.NET (including the runtime repo) is licensed under the [MIT](LICENSE.TXT) license.
