# Idea: Tauriel - An opinionated Tauri-like port to Dart

I'd like to create a Tauri-like SDK/framework for Dart, which would allow developers to build cross-platform desktop and mobile applications using Dart. The idea is to provide a simple and efficient way to create native desktop applications with a modern UI, while also leveraging the power of Dart. 

Like Tauri, this SDK/framework should use a webview to render the UI, allowing developers to use HTML, CSS, and JavaScript for the frontend. The backend would be written in Dart, providing access to native APIs and functionality.

The framework should be very pragmatic and focused on providing a great developer experience. It should be easy to set up and use, with a simple API that abstracts away the complexities of native development. 

HTMX should be used for the UI layer, allowing developers to create dynamic and responsive interfaces without needing to write a lot of JavaScript. The framework should be very opinionated when it comes to this, and integrate HTMX deeply into the Dart backend. 

Some more thoughts on how this Dart SDK should work: 
- It should be more opinionated than Tauri, i.e. only Dart as language / runtime, and only one framework (to beging with at least)
- The SDK should be very focused on efficiency, being lightweight and performant
- I want to use HTMX (https://htmx.org/) as core frontend library
- Regarding UI components, I want to be opinionated on this as well and use a suitable existing component library (highly web-standards based). The idea is to have a modern and visually appealing set of components that are easy to use and customize. Unlike HTMX though, and make it possible to use other component libraries as well (e.g. via web components or similar), but the default should be a specific one that is well integrated with HTMX and the overall framework.
- I want to create a port of the Thymeleaf templating library Thymeleaf templating library (see https://www.thymeleaf.org/, https://www.thymeleaf.org/documentation.html, https://github.com/thymeleaf/thymeleaf etc). The main purpose here is to more efficiently work with natural HTML templates in Dart web applications. Note that is could be covered by a separate package / project.
- I'm thinking the backend could use Dart Shelf or similar
- Absolutely no use of Node/npm

I'd like to primarily focus on the core features, that delivers the maximum impact compared to the compexity of both the SDK itself, and also how it's used (think 80/20).
