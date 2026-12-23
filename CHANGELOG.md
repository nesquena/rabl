# CHANGELOG

## Unreleased

### Changes that can affect existing apps

* `Rabl::Engine`'s internal `@_settings` is now a `Hash` subclass, `Rabl::Builder::Settings`, that holds only the kinds of setting (`attributes`, `node`, `child`, `glue`, `extends`) the template declares and creates a kind's list when code first reads it. Code that reaches into it may see differences; the main ones: `@_settings[kind]` returns a list to read or append to, also before the first `apply` (0.19.2 returned `nil` there); iterating it, `keys`, `key?`, `fetch` and plain-Hash copies such as `to_h` see only the kinds declared or read so far; and a Marshal or YAML dump of an engine names the new class, which an earlier rabl can't load. An attribute declared without options now shares one frozen options hash, so copy a setting's `:options` before changing it (@dpep)

### Fixes

* Under Rails, editing a partial whose name has a hyphen or a capital letter (`extends "posts/user-card"` with a `_user-card` file) now changes the template digest in rabl's cache keys. rabl cut such a name short when it looked for a template's dependencies, so cached output stayed stale after the edit. The digests of templates that name such partials change once, so their cached output is rebuilt once after upgrading (@nesquena)
* `partial`, `extends`, `Engine#to_json` and `Engine#to_dumpable` no longer change the options hash they are given: passing the same hash to `partial` twice raised `ArgumentError`, and a frozen hash raised `FrozenError` (@nesquena)
* Fix rendering in an app that defines a top-level `SETTING_TYPES` constant before loading rabl: rabl then skipped defining its own, so templates raised `TypeError` or rendered without some of their settings (@nesquena)

### Other changes

* An engine allocates the list for a kind of setting (`attributes`, `node`, `child`, `glue`, `extends`) when the template first declares one, rather than all five each time it is applied, and `attribute` calls without options share one frozen empty hash instead of each getting a new one. Measured outside Rails on 2,000 objects, each rendered on its own to JSON, Ruby 3.3, YJIT off: a flat template (three `attributes`) allocated 3.7% fewer objects with `cache_sources` off and 7.5% fewer with it on; a template with `attributes`, a `node`, and a `child` that uses `extends` allocated 6.0% and 8.1% fewer; a template of nested `child` blocks allocated 6.6% and 8.3% fewer, with up to about 5% fewer garbage collections. CPU time did not change beyond the noise. The output is unchanged (@dpep)
* Applying an engine allocates less: adding a setting no longer builds the argument list of `Settings#default`, copying the context scope's instance variables builds no second array, `:locals` builds no empty hash, and a nested template's defaults are set without building and merging a hash. Measured as above with `include_json_root` and `include_child_root` off and `cache_sources` on: a flat template allocated 7.0% fewer objects, a template with a `child` that uses `extends` 14.0% fewer, and the same template with the child written inline 10.4% fewer. CPU time did not change beyond the noise. The output is unchanged (@dpep)

## 0.19.2 (Dec 2, 2026)

### Other changes

* With `replace_empty_string_values_with_nil_values` or `replace_nil_values_with_empty_strings` on, a rendered hash is copied only when one of its values is replaced, rather than rebuilt at every level for every object. Measured outside Rails on a 50-item collection whose template has three `attributes`, one `node` returning a hash and one `child`, with nothing to replace, Ruby 4.0.10, YJIT off: either option went from 3220 allocations per render to 1970, the same as with both off; the render time moved within the noise (about 1.1 ms). A hash with values to replace is still copied, and a hash a `node` returns is still never changed in place. The values are unchanged. As when both options are off, a hash with nothing to replace, at any depth, is now the object the template was given (such as a `node`'s hash) rather than a copy, so if you change a rendered hash afterwards (`:format => 'hash'` or `'dumpable'`, or `Engine#to_hash`), deep-copy it first. A copied hash keeps its class and default (a `HashWithIndifferentAccess` stays one) (@basex)

## 0.19.1 (Nov 5, 2026)

### Other changes

* With `camelize_keys` on, a key is camelized once and remembered rather than for each item of a collection: a collection hands the same names out for every item, and camelizing one takes about 0.5 µs and six objects for a one-word name and about twenty for one with three words. Measured on a 50-item collection whose template has three `attributes`, one `node` and one `child`, six key names per item, YJIT off: with `camelize_keys = :lower` the render went from about 582 µs and 4050 allocations to about 457 µs and 2000 on Ruby 3.3.12, about 1.3x, and from about 592 µs and 4054 allocations to about 464 µs and 2004 on Ruby 4.0.7, where the same render without `camelize_keys` takes about 444 µs and 2000 on 3.3.12 and 453 µs and 2004 on 4.0.7 and is unchanged, so a template with more keys per item gains more. The names are kept in two maps, one per case style, so each style keeps its own; a map is emptied when it holds 10,000 names and a name longer than 128 bytes is camelized each time rather than kept, so a template that names keys at runtime (`node(field.key)`, `attribute :as => "field_#{i}"`, a name taken from user input) cannot grow it without bound. A name is kept as a frozen copy, because a Hash keeps an unfrozen String subclass such as `ActiveSupport::SafeBuffer` as it is and a caller that changed such a name in place would file another name under the camelized value; and a name keeps the acronyms it was first camelized with, so an inflection added after a name was first seen doesn't reach that name. The output is otherwise unchanged (@tagliala; change written by DeepSeek Flash)

* A template a collection uses for each item through `extends` or `partial` is now read and resolved once per render rather than once per item. With the default `cache_sources` off, every item ran the whole lookup itself: outside Rails, with a view path passed and one in `Rabl.configuration.view_paths`, which `Rabl::Renderer`'s lookup adds to it, one lookup costs about 117 µs and 62 allocations on Ruby 4.0.7 and about 110 µs on 3.3.12, YJIT off, against 1.8 µs and 4 with `cache_sources` on. The sources a render reads are now collected for the length of that render and dropped when it returns, so a template changed between renders is still read again, one changed while the render runs is not read again until the next render, and a render that raises leaves nothing behind. A render started inside the collection (a `Rabl::Renderer` in a `node`, a nested render under Rails) uses the collection it finds, whose keys are complete, so the render around it keeps its own sources. Outside Rails the collection keys a lookup by the values it depends on (the format, the locale, the default locale and the object its fallbacks come from, the app's views under Sinatra) and not by the numbers `LOOKUP_IDS` and `MANUAL_LOOKUP_IDS` keep for the life of the process, so the collection's keys add nothing to those tables nor to `I18n.fallbacks`. With `cache_sources` on or off, a template with more than one candidate file for a name still asks I18n for the locale's fallbacks when it ranks them, which keeps that locale in `I18n.fallbacks`, as it did before; with `cache_sources` on the tables and `I18n.fallbacks` also gain an entry per locale looked up in, as before. Under Rails the numbers come from the lookup details and view paths Rails itself keeps, so they are used as they are and a view path prepended for one request adds one, as it does to Rails; a Padrino lookup, which depends on the request's controller and content type, is not collected per render. Measured outside Rails on a 50-item collection whose template is three `attributes`, one `node` and one `child` plus `extends "posts/show"` (the same output as one template with all of them), the render went from about 5.8 ms and 7540 allocations to about 0.95 ms and 4456 on Ruby 3.3.12, about 6.2x, and from about 7.0 ms and 7244 allocations to about 1.0 ms and 4454 on Ruby 4.0.7, about 7.0x; a heavier template, with two more `node`s, a `child`, a `glue` and a `partial` per item, went from about 12.1 ms and 16649 allocations to about 2.2 ms and 10480 on 3.3.12, about 5.4x, and from about 13.8 ms and 16103 to about 2.3 ms and 10522 on 4.0.7, about 5.9x, so the gain follows how much of the per-item cost the lookup was. Under Rails 8.1.4 on Ruby 4.0.7, rendering the same collection through `ApplicationController.render` with `cache_sources` off went from about 2.7 ms and 6376 allocations to about 1.9 ms and 5203, about 1.4x, where the same render with `cache_sources` on takes about 1.8 ms either way: Rails repeats a lookup in about 17 µs per item, the difference between that render with `cache_sources` on and off on the same code, against about 117 µs for the manual lookup, so it has less to save. The one-template version of the output is unchanged within the noise, one allocation more (the render's own collection), and a single object using `extends` allocates about ten more objects than before (the render's own collection, and a frozen copy of each lookup's template name and view paths). The output is unchanged (@tagliala; change written by DeepSeek Flash)

* `Rabl::Builder#cache_results` and `Rabl::Engine#cache_results` now ask their cheapest question first: whether `cache_all_output` is on, and whether the template set a cache key, before asking whether caching is configured. Under Rails that second question is `ActionController::Base.perform_caching`, a delegated call that allocates an object and takes about 250 ns on Ruby 4.0.7, Rails 8.1.4, YJIT off; with the defaults (`cache_all_output` off, no `cache` in the template) its answer could not change the guard, and it was computed once per object built and once per engine rendered. On Ruby 4.0.7, where the call allocates one object, a 50-item collection whose template has one `child` (100 builders, 51 engines) saves those 151 allocations and about 40 µs per render, about 1.08x; on Ruby 3.3 it allocates two, so the same collection saves 302. A single object saves 4 allocations and about 1 µs. The output is unchanged; with `cache_all_output` on, the builder runs the same checks in the cheap-first order, and an engine whose template sets no cache key still skips the call. Outside Rails both checks are plain configuration reads, so the difference is inside the noise and the allocation count is unchanged (@tagliala)

## 0.19.0 (Nov 1, 2026)

### Requirements

* Require ActiveSupport 6.1 or newer, and so Rails 6.1 or newer under Rails. The code rabl kept for Rails 2 to 5 (their template handlers, digestors and template lookups) is removed; Rails 6.1 and newer, Sinatra and Padrino render as before. Apps on an older Rails or ActiveSupport can stay on 0.18.x (@nesquena)

### Fixes

* Load rabl's Rails integration on Rails 9 and later: rabl recognised Rails 3 to 8 by the first digit of `Rails.version`, so on a newer Rails the railtie and the `.rabl` template handler never loaded and actions rendered empty responses. rabl no longer checks the Rails version, so its integration loads on every Rails from 6.1 on, with no upper bound; Rails 6.1 to 8 load the same parts as before (@nesquena)
* Fix rabl defining a top-level `LRU` class for its own cache, which raised `TypeError: superclass mismatch for class LRU` in apps with an `LRU` class of their own; it is now `Rabl::CacheEngine::LRU` (use that name if your code used rabl's `LRU`). Once that cache (used outside Rails) held its 100,000 entries, each write also copied every key to drop the oldest one, about 0.5 ms per write; it now drops the same entries in a few µs (@nesquena)
* Fix `Rabl::Renderer` and `Rabl.render` raising `NoMethodError` (`undefined method 'underscore' for nil`) for an object, or a collection, whose class has no name, such as a `Struct.new` or `Class.new` object. The renderer sets an instance variable named after the object's class (`@post` for a `Post`); for an unnamed class it now sets none, and the template gets the object as for any other (@nesquena)

### Other changes

* `Rabl::Renderer#process_source` and the JSONP callback check in `Rabl::Engine` answer their yes/no question about a string with `String#include?` and `Regexp#match?` instead of `=~`, which built a `MatchData` neither check read: creating a renderer for a template string is about 1.2x faster and allocates 3 objects fewer, a full render about 2% faster and 3 objects fewer, and a render with `enable_json_callbacks` 3 objects fewer. The output is unchanged, and a source that is not valid in its encoding still raises the same `ArgumentError: invalid byte sequence in UTF-8`, from `Engine#eval_source` when it has a newline and from the template lookup when it doesn't; a source in a non-ASCII-compatible encoding, such as UTF-16LE, still raises `Encoding::CompatibilityError` from the check, now with Ruby's `incompatible character encodings` message rather than `incompatible encoding regexp match` (@tagliala; change written by DeepSeek Flash, reviewed by Claude Opus 5.5 and Claude Fable 5.1)
* CI now generates fresh Rails 7.2, Rails 8.1 and Sinatra apps that use rabl from the checkout and runs their tests (`test/apps/build_and_test.sh`), in place of the checked-in fixture apps for Rails 2 to 6 and Padrino under `fixtures/`, which CI never ran. No change to the gem (@nesquena)
* README: a `child` block is passed the child's data (e.g. the posts) and a `glue` block the glued object, not the parent, with examples that run; the partial example passes the post (`:object => post`, not `:post`); the JSON engine is Oj when it is loaded and Ruby's JSON otherwise (yajl isn't used); and under Rails, Rails sets the content type from the template's format. No behaviour change (@nesquena; reported by @nirvdrum in #393 and @adie in #580)
* The gem's rubygems.org page links the changelog, source code and issue tracker, and pushes to rubygems.org now require MFA (@nesquena)

## 0.18.0 (Oct 31, 2026)

### Requirements

* Require Ruby 2.7 or newer. rabl hasn't loaded on Ruby 1.9 since 0.16.0, and 2.0–2.6 are long past end of life; apps on older Rubies can stay on 0.17.0 (@nesquena)

### Changes that can affect existing apps

* Every cache key changes once in this release (keys now start with `rabl-v2/` instead of `rabl/`), so no entry cached by an earlier version (which lacks this release's output fixes) is served after upgrading: expect a cold cache once. Old entries are never read again and expire under your store's own policy; in a store without expiry (a file store, or Redis without a TTL), delete keys starting with `rabl/` to reclaim the space. If you delete or match rabl's keys yourself (e.g. `delete_matched`), use the `rabl-v2/` prefix. Fragments Rails caches itself (a rabl template inside an ERB `cache` block, or `render …, cached: true`) are keyed by Rails, so clear those when upgrading. Template paths in keys are relative to the working directory, so only templates outside it get new keys when the application moves (@nesquena)
* Include the template's identity (its source, location and view path, or the Rails template digest) and the options that shape nested renderings in cache keys, so different templates, child blocks, formats, or an object and a collection caching the same key no longer share cached output (@nesquena)
* Validate JSONP callback names, write callbacks as `/**/name(...)`, and apply them after the cache so cached output never includes a callback. With `enable_json_callbacks` on, a `callback` parameter that isn't a JavaScript function name (ASCII letters, digits, `_` and `$`, optionally dotted, at most 128 characters) now renders plain JSON, and a valid one gets the `/**/` prefix, as with Rails' `render json:, callback:`. Browsers need no change; clients that compare the response text, or send other callback names, must be updated (@nesquena)
* `child :name` on a collection is now keyed by the name you wrote, the same as `child :name => :name`. Before, rabl used the relation's table name or the first item's class, so `child :units` on `has_many :units, through: ..., source: :product_unit` rendered `"product_units": [{"product_unit": ...}]` and two associations on one table overwrote each other. Existing apps whose association or method name differs from its table or item class get the new key and item root (`"units": [{"unit": ...}]`); to keep the old output, write the name: `child :units => :product_units`. Item roots are the singular of the name you wrote (`child :data` gives `"data": [{"datum": ...}]`), and with `:root => :other` the key is `other` while items are still named after the symbol (`child :favorites, :root => :likes` gives `"likes": [{"favorite": ...}]`). `child @collection` without a name is unchanged (@nesquena; reported by @jifka in #394)
* `child @items, :root => :name` now keeps its key when `@items` is empty or nil, rendering `"name": []` or `"name": null` (`<name type="array"/>` or `<name nil="true"/>` in XML), the same as `child @items => :name`. Before, the key was left out; existing apps using the `:root` form will see the new key for empty or nil data. To keep leaving it out, add a condition: `child @items, :root => :name, :unless => lambda { |_| @items.blank? }`. Other blank data (`false`, `""`) and a false `:if`/`:unless` still leave it out (@nesquena; reported by @Kinaan in #725)
* XML: a collection with an explicit `:object_root` now wraps each item once, in the object root. `collection @categories, :root => "data", :object_root => "category"` rendered `<data type="array"><datum><category>...</category></datum></data>` and now renders `<data type="array"><category>...</category></data>`. Existing XML clients of such collections lose the extra element and must read the items directly; JSON output and collections without `:object_root` are unchanged (@nesquena; reported by @jeffleeismyhero in #581)
* With Oj 3.17.7 or newer, `require 'rabl'` no longer overwrites Oj options the app has already set. If `Oj.default_options` still has Oj's shipped `mode`, `time_format` and `use_to_json` when rabl is loaded, rabl sets them globally as before (`mode: :compat, time_format: :ruby, use_to_json: true`); if the app (or a library loaded earlier) already chose any of them, they are left alone, and rabl passes `Oj.dump` only the options that differ from Oj's global ones, so rabl's JSON is unchanged. Options the app changes after loading rabl still apply to rabl's output as before: `time_format`, `use_to_json`, and `mode` when it is `:compat`, `:rails` (which escapes `<`, `>` and `&`) or `:custom`; a `:strict`, `:null` or `:object` mode set after loading rabl no longer makes rabl's JSON raise or drop values (it stays `:compat`). What changes for apps on Oj 3.17.7+ that set Oj options before loading rabl: their own `Oj.dump` calls, and a custom `config.json_engine` that calls `Oj.dump(obj)` without options, now use the app's options instead of rabl's (pass `Rabl.configuration.oj_dump_options`, or use `config.json_engine = Oj`, to get rabl's). With older Oj, behaviour is unchanged: rabl sets its options globally at load and calls `Oj.dump(obj)`, because Oj before 3.17.7 passes per-call options on to `to_json`, which json 3.x rejects (@nesquena; reported by @BuonOmo in #744)
* Fix XML collection items ignoring inflections that match only the underscored name: Array#to_xml singularizes the dasherized name, so with `inflect.irregular 'lesson_progress', 'lessons_progresses'`, `collection @progresses => :lessons_progresses` rendered `<lessons-progress>` items; they are now `<lesson-progress>`, for child collections and arrays returned by `node` too. A name changes when an app inflection that matches the underscored name but not the dasherized one is newer than the rule ActiveSupport applies to the dasherized name: a rule written in underscored form (the irregular above), an underscored uncountable word (`inflect.uncountable 'user_settings'` now gives `<user-settings>` items instead of `<user-setting>`), or a rule using `\w` (`inflect.singular(/^(\w+)ves$/, '\1ve')` now gives `<orange-grove>` for `:orange_groves` instead of `<orange-grofe>`). Built-in inflections, inflections written with dashes (the workaround in #559), acronyms and arrays with their own `to_xml` render as before. XML clients that read these items must use the new names (@nesquena; reported by @passalini in #559)
* Fix `:root` and `:child_root` given to the engine being ignored in favour of the global `include_*_root` setting, a regression since 0.11; they now win for every entry point, e.g. `Rabl::Renderer.new(..., :root => true)` and Sinatra/Padrino `rabl :template, :root => false`. If you pass these options and relied on them being ignored, remove them (@nesquena; reported by @ninkibah in #486)
* Fix options passed with an alias, as in `child :posts => :items, :if => ...`, being ignored (Ruby folds them into the data hash), and allow conditions on a `node` without a name (`node(:if => ...) { ... }`). Each method takes only its own options out of such a hash: `child` takes `:if`, `:unless`, `:root` and `:object_root`; `glue` takes `:if` and `:unless`; `collection` takes `:root` and `:object_root`. A Hash given to one of them with some of those keys plus exactly one other key whose value is a String or Symbol is now read as an alias with options, when no options are passed separately. To keep options apart from the data, pass them as their own hash: `child({ :posts => :items }, :if => ...)` (@nesquena; reported by @vimutter in #455 and @jfeust in #395)
* Fix `attributes :format` (or any name of a private Kernel method) on objects backed by `method_missing`, such as Hashie::Mash or Mongoid dynamic fields, calling the Kernel method. Objects whose `respond_to_missing?` is true for one of their own private methods (e.g. a Draper decorator with `delegate_all` and a private helper of the same name) now get `method_missing` or delegation instead of the private method; make the method public if the template should call it (@nesquena; reported by @johnvoloski in #533)
* Fix `object @foo => 'foo'` (a String alias) naming the root "string" instead of "foo". Clients reading the `string` root must read the alias you gave (@nesquena; reported by @aripollak in #619)
* `extends` on a collection of plain Hashes now renders each Hash's own values. Before, the item handed to the extended template was re-read as rabl's `@object => :name` syntax (one key) or as a collection (several keys), so `collection @friends` + `extends 'friends/show'` rendered `[{"uid":"uid"}]` or `[{}]`, or raised. Existing apps rendering Hash items through `extends` get the real values instead of that output, so update clients that relied on it; the alias syntax in `object`, `collection`, `child`, `glue` and an explicit `:object` option to `extends` or `partial` is unchanged. Unchanged too: an unnamed `collection @hashes` still takes its item root from the first Hash (name it, e.g. `collection @friends => :friends`) (@nesquena; reported by @ericgross in #396)
* Fix `escape_all_output` escaping values twice outside Rails (`a&amp;amp;b`) when they are rendered through `child`, `glue`, `extends` or `partial`; nested templates are now escaped once, with the template they are part of. Under Rails, a node that turns `partial` output into a string (e.g. `partial(...).to_json`) was escaped twice too and is now escaped once. Cached nested fragments now have their own cache keys. Clients that unescaped such values twice must now unescape them once (@nesquena)
* Fix `extends` and `partial` templates looked up during an HTML request on Rails 7.0 and higher: rabl asked Rails' lookup for the JSON format as a String, which Rails 7.0+ never matches, so the lookup always failed and rabl fell back to its own file search, which ignores the locale and variant (it took the first such file in alphabetical order: `base.fr.json.rabl` for every locale, and `base.json+mobile.rabl` with or without the `+mobile` variant). For the default `.rabl` handler's renders, they are now looked up the same way as for a JSON request. Apps rendering RABL with the default handler for HTML requests on Rails 7.0+ now get the template a `.json` request for the same page gets, where they got a different one before; if a page relied on the template it got before, give that template a name of its own and `extends` it by that name (@nesquena)
* Under Rails, a template rendered in a format other than JSON during an HTML request (e.g. `Rabl.render(@post, 'posts/show', :format => :xml, :scope => view_context)` in an HTML action) now finds the template itself, its `partial`s and its `extends` (nested ones too) in that format, on every Rails version. Before, the template and its `partial`s were found as JSON (`show.json.rabl`) while a top-level `extends` used the rendered format, and with caching on such a render could share cached output with the same render during a JSON request. Apps rendering a JSON-named template this way now get the template named for the rendered format (`show.xml.rabl`) when there is one; to keep the JSON one, give it a name of its own and render it by that name. Renders during `.json` or `.xml` requests still find templates in the request's format (@nesquena)
* Outside Rails' own lookup (Sinatra, Padrino, `Rabl::Renderer`, and templates Rails can't find, such as those in `config.view_paths` or a `:view_path` option), `extends` and `partial` now pick the template for the format being rendered and the current locale, as Rails does. Before, they took the first file in alphabetical order: `show.json.rabl` when rendering XML next to `show.xml.rabl`, and `base.fr.json.rabl` for every locale next to `base.json.rabl`. In each view path in order, and the template before the partial, rabl now prefers a file named for the locale and format (`show.fr.json.rabl`), then the locale (`show.fr.rabl`), then the format (`show.json.rabl`), then neither (`show.rabl`); the locales are `I18n.locale`, its fallbacks and the default locale (under Rails, the lookup context's locales). When no file in any view path matches, it takes the first file found, as before, so no template that was found goes missing. What changes for existing apps: templates for several formats or locales under one name now render for their own format or locale; a `show.rabl` next to `show.json.rabl` is now used for formats other than JSON; and a matching template in a later view path now wins over one named for another format or locale in an earlier path. To keep rendering a particular file, give it a name of its own and `extends` it by that name. `cache_sources` keeps these lookups apart by format and locale. The template Sinatra or Padrino renders first is still found by Sinatra or Padrino (@nesquena)

### Fixes

* Ignore `extends` called while a template renders, e.g. inside a `node` block, with a warning, instead of writing rabl's internal settings (including the view path) into the response and adding the template to later elements of a collection; `attribute`, `node`, `child` and `glue` called there keep working but now warn too. Use `partial` there (@nesquena; reported by @barmstrong in #477)
* Fix XML rendering outside Rails raising `NoMethodError` for `to_xml` unless the app had loaded ActiveSupport's XML conversions; rabl now loads them, and explains when the `builder` gem is missing (@nesquena)
* Fix JSON rendering without Oj raising `NameError` (`uninitialized constant JSON`) unless the app had loaded the json library; rabl now loads it when Oj isn't available (@nesquena)
* Fix `config.xml_options` being ignored when set after the first XML render: rabl kept the options it read on that render. Each XML render now uses the current `xml_options`; the defaults are unchanged (@nesquena)
* Fix `extract_options!` being undefined (a `NoMethodError`) when nothing else had loaded ActiveSupport's Array extensions, e.g. in Sinatra apps (@A1bi)
* Fix caching outside Rails: rendering a cached collection raised `LocalJumpError`, and cached collection fragments were never read back. Sinatra, Padrino and `Rabl::Renderer` cache with `config.perform_caching = true` (@nesquena; reported by @destroytoday in #582)
* Fix cached `child` nodes in a collection being flattened (or dropped, for a child collection) on a cache hit (@nesquena)
* Fix cache keys in templates rendered for each item (`extends`, `partial`, `child`) that use the instance variable the template names in `object` or `collection`, such as `cache @user` or `cache ['v1', @topic]`: `object @user` takes the item, but `@user` keeps the outer template's value (or nil), so every item shared one cache entry and could render another item's cached output. The same applied to a template rendered by `Rabl::Renderer` for an object its instance variable doesn't hold (`object @article` rendered with a `Post`). When such a key has that variable but not the item, the item is now added to it, so each item gets its own entry; the rest of the key (e.g. `current_user`) is kept. When the variable is nil, any nil part of the key counts as it, so a key with a nil part (such as an anonymous `current_user`) gets the item added too. Keys that already include the item, such as those using `root_object`, are unaffected by this fix (@nesquena; reported by @quidproquo in #490 and @chancancode in #391)
* Fix `NoMethodError` (`undefined method 'replace_engine' for nil`) when rendering a cached collection whose `read_multi` results can't be matched to the templates that asked for them, for example with a custom cache engine whose `read_multi` returns other keys than it was given (such as tenant-prefixed ones). Such results are now skipped and rendered as cache misses; to get cache hits, return the keys `read_multi` was given (@nesquena; reported by @Ed-Whitwell-The-Intern in #784 and @BastianHofmann in #639, root cause found by @djlmills)
* Fix `cache_sources` serving one request's template to another when `extends` or `partial` resolves to a different file per request. Under Rails the source cache is now keyed by the request's format, the lookup details (locale, variants, handlers and registered details such as versioncake's versions) and the view paths, and under Sinatra and Padrino by the app's views, so `show.xml.rabl`, `show.json+mobile.rabl`, `show.fr.json.rabl`, versioncake's `show.json.v2.rabl`, a template in a prepended view path, or the same name in another mounted app's views are no longer replaced by whichever was looked up first. Apps with `cache_sources` on keep one cache entry per distinct lookup, and a lookup through a view path that has no path of its own (a custom resolver without `to_path`), or with a lookup context whose details can't be listed (one wrapped in a delegator), is no longer cached (@nesquena; reported by @alepore in #493)
* Fix `escape_all_output` changing the app's own arrays and hashes in place (and re-escaping cached fragments outside Rails on every render), raising `FrozenError` on frozen hashes and arrays, and raising `NameError` for `ERB` outside Rails (@nesquena)
* Errors raised in a template now point at the template's file and line. Under Rails, the backtrace named `(eval at .../rabl/engine.rb)` instead of the `.rabl` file, so the error page showed the wrong line; with `Rabl::Renderer`, `Rabl.render`, Tilt, Sinatra and Padrino the file was right but the line was one too high. This covers errors at the top level, in `node`, `child` and `glue` blocks, in `extends` and `partial` templates, syntax errors, and the location in the warning for `extends` inside a `node` block (@nesquena; reported by @jontonsoup in #423)
* Errors raised in a Sinatra inline template (one after `__END__` in the app's file) now point at the template's line in that file; they pointed at the line within the template instead, i.e. at the top of the app's file (@nesquena; refs #423)
* Fix templates saved with a UTF-8 byte order mark (as some Windows editors save files) raising `NoMethodError` for an invisible-prefixed `object` (or whatever the first word is); the mark is now ignored, under Rails, Sinatra, Padrino, Tilt and `Rabl::Renderer`, and in `extends` and `partial` templates (@nesquena)

### Other changes

* Allow BSON >= 2.0 (@tagliala)
* Support frozen string literals: rabl's files are marked `# frozen_string_literal: true`, and the suite runs with `--enable-frozen-string-literal` (@tagliala)
* Speed up template lookups with `cache_sources` when there are many view paths (@pharris2411)
* README: `camelize_keys` applies to the attribute, node and child names rabl builds, not to root names or to keys inside a hash a `node` block returns; documents the `deep_transform_keys` workaround. No behaviour change (@nesquena; reported by @apuntovanini in #701)
* README: caching outside Rails, what `cache_all_output` keys include (don't use it for output that differs per viewer), nil parts in per-item cache keys, and rendering through the controller (`PostsController.render`) outside a request to get the same cache keys as a request, e.g. to warm the cache. No behaviour change (@nesquena; reported by @blotto in #546)

## 0.17.0 (Nov 26, 2024)

* Support for Rails 8 (@basex)

## 0.16.1 (Oct 10, 2022)

* Fix ArgumentError when there are no keyword arguments for Ruby < 2.7 (Thanks @sylvain-8422)

## 0.16.0 (August 21, 2022)

* Add "except" option to `extends` (Thanks @perryqh)
* Fix `ArgumentError` when block given with keyword arguments (Thanks @kyoshidajp)
* Add Ruby 3.1 to the CI matrix (Thanks @petergoldstein)
* Document Rabl setting `oj`'s mode (Thanks @ghiculescu)

## 0.15.0 (December 30, 2021)

* Support for Rails 7 (@tagliala)
* Improvements to unit testing
* Miscellaneous other bug fixes

## 0.14.5 (May 29th, 2021)

* Restrict and validate the `to_***` methods available within engine (Brian McFadden)

## 0.14.4 (April 1st, 2021)

* Test against latest Ruby versions
* Exclude yarn lock
* Remove non-required files from the .gem

## 0.14.3 (April 22nd, 2020)

* Fix regression on Rails 4.2 (@tagliala)

## 0.14.2 (September 10th, 2019)

* Made Rails 6 compatible (@jpawlyn)
* Drop EOL'd property from gemspec (@olleolleolle)

## 0.14.1 (April 28th, 2019)

* Many adjustments and various non-breaking fixes
* Improvements to caching (@zenspider)
* Fix tests for Rails 5 (@robertoz)

## 0.13.1 (October 21st, 2016)

* Further compatibility with Rails 5

## 0.13.0 (July 15th, 2016)

* Compatibility with Rails 5

## 0.12.0 (February 13th, 2016)

* Compatibility with ruby 2.3.0 (@vmeyet)

## 0.11.8 (January 10th, 2016)

* Check that the Rails module has the .version method before invocation (@caldwecr)
* Adds nominal rails5 support (@lsylvester)

## 0.11.7 (December 6th, 2015)

* Use empty hash as default cache options (@infertux)
* Update ERB::Util link in README (@mortonfox)

## 0.11.6 (January 26th)

* Fix resolve_condition and simplify call_condition_proc (@vmeyet)
* Respect eagerly loaded collections by not always calling #to_ary (@DouweM)
* Move creation of options and engine in tilt template to avoid threading issues (@jseriff)

## 0.11.5 (December 5th)

* Check if context_scope includes ".settings.views" for Sinatra (@LTe)
* Fix view path issue for partials (@LTe)

## 0.11.4 (November 7th)

* FIX Get MultiBuilder to behave properly around nil engines (@DouweM)

## 0.11.3 (November 3rd)

* FIX error when attempting to cache empty child collections (@DouweM)
* FIX bug causing Rails 4 cache digests never to be appended (@DouweM)

## 0.11.2 (October 26th)

* FIX Don't put nil into builder engines when glueing nil object (@DouweM)

## 0.11.1 (October 19th)

* NEW #417 Major rewrite caching layer to be much faster using read_multi (@ahlatimer, @DouweM)
* FIX #589 Use set to speed up is_collection method check (@ccocchi)
* FIX #584 Fix issues with newer releases of oj gem (@DouweM)

## 0.11.0 (August 16th)

* Restore ruby 1.8 compatibility (@s01ipsist, @patrickdavey)
* Fix Rabl::Tracker to match paths with numbers (@szimek)
* Fix caching of a recursive template (@bonobos)
* Fix cache for non-rails apps (@t-k)
* Escape output all at once to properly escape content (@bholzer)
* Add hashie mash to known object list (@nguyenmighty)
* Remove root object when set to false value (@mrThe)

## 0.10.1 (May 28th)

* Fix nasty formatting bug that broke XML (@bhicks)

## 0.10.0 (May 24th)

* Fix typo in readme about new options (@PikachuEXE)
* Use the request format for source lookup (@omgitsads)
* Simplify rendering methods with refactor (@bhicks)
* Reset format and scope options for each request (@bhicks)
* Convert keys to ensure uniqueness (@swalkinshaw)
* Add fallback for child name if its nil (@swalkinshaw)
* Apply replace_xxx_values recursively within nested values (@igas)

## 0.9.4.pre1 (March 30th)

* NEW #527 Add configuration excluding empty values in collections (@addbrick)
* FIX #516 Set default root_object lazily (@DouweM)
* FIX #540 Fix cache digest in Rails 4.1 (@huoxito)
* FIX #534 Bug with management of empty string values (@nickkov89)
* FIX #519 JSON in README (@shirish4you)
* NEW #514 Add configuration to exclude nil values (@oharsta)

## 0.9.3 (December 5th)

* FIX Send engine options through from render call (Thanks @bhicks)
* FIX Cleanup compile_hash method through refactoring complexity (Thanks @bhicks)
* FIX #503 handling render case with no lookup_context in Rails 4
* FIX #502 fix regression in render when object is nil with explicit root name

## 0.9.2 (November 21 2013)

* FIX #508 by avoiding new proc syntax breaking 1.8.7

## 0.9.1 (November 17 2013)

* NEW #507 Resolve conditionals for extends (Thanks @micahcraig)
* NEW #453 Support for symbol conditionals (Thanks @leoc)

## 0.9.0 (October 14 2013)

* FIX #497 Renderer should support partial caching and a digestor bug fixed (Thanks @siong1987)

## 0.9.0.pre3 (Sept 22 2013)

 * FIX #495 Digest cache when rendering from controller (Thanks @siong1987)

## 0.9.0.pre2 (Sept 02 2013)

 * FIX #142 Better resource resolution for AR Scopes
 * Adds Rails 4 test fixture   (Thanks @siong1987)
 * Adds Rails 4 cache digestor (Thanks @siong1987)
 * Child now supports `object_root` and `root` arguments like 'collection'
 * FIX #486 Prioritize to_hash options to allow setting root

## 0.8.6

 * FIX #142 #467 Do not use a collection as the default object. (Thanks @mrbrdo)
 * NEW Options hash for glue function added (Thanks @sassysolutions)
 * FIX #470 Better template lookups when Padrino is defined (Thanks @LTe)

## 0.8.5

 * FIX #386 Support disabling root on child calls (Thanks @digger69)

## 0.8.4

 * NEW #411 Add "replace nil values with empty strings" option (Thanks @manuelmeurer)

## 0.8.3

 * Closes #421 bug with locals in engine

## 0.8.2

 * Passing locals when rendering templates via partials or inheritance (Thanks @simsalabim)

## 0.8.1

 * Fix to respect @collection :root for xml output (Thanks @chinshr)

## 0.8.0

 * Remove multi_json dependency, simpler JSON handling

## 0.7.10

 * Add early support for Rails 4 (Thanks @jopotts)
 * Add configuration option for raising on missing attributes (Thanks @ReneB)
 * Allow caching outside the Rails environment (Thanks @flyerhzm)
 * Fix template lookup on Rails (Thanks @vimutter)

## 0.7.9

 * Replace yajl with oj in docs and tests
 * Fix handling of empty children arrays with tests (Thanks @sethvargo)

## 0.7.8

  * Additional fix for attribute conditional support

## 0.7.7

  * Fix #344 to avoid: "warning: default `to_a' will be obsolete"
  * Fix #356 by adding 'known object classes' like struct to be recognized as objects.
  * Fix #354 by adding 'if' and 'unless' to `attribute` (Thanks @andrewhubbs)

## 0.7.6

  * Fix render behavior by separating data_object and data_name in engine
  * Fix regression with 'child' behavior with nil on extends (with tests)

## 0.7.5

  * Avoid incorrectly setting implicit objects for 'object false' partials

## 0.7.4

  * Fix issue #347 with extends failing for custom object templates

## 0.7.3

  * Fix issue #342 with nil case for format checking in engine `request_params`

## 0.7.2

  * Set instance variables for locals in engine instead of renderer (Thanks @geehsien)
  * Changes default JSON engine for Rails, move logic to separate class (Thanks @shmeltex)

## 0.7.1

  * Improved renderer interface (Thanks @siong1987)
  * Pass current object into blocks (Thanks @braddunbar)

## 0.7.0

  * Use source_format when looking up partials (Thanks @databyte)
  * Add README note about render_views (Thanks @databyte)
  * Add support for Rails 3.2+ sending custom mime types (Thanks @databyte)
  * Add option to define his own cache_engine (Thanks @shingara)

## 0.6.14

  * Fix RSpec under Rails 3, use render_views to test output (Thanks @agibralter)
  * Fix extends allows passing in local object when root object is specified

## 0.6.13

  * Small tweak to is_collection detection (look for each and map)
  * Adds `include_child_root` configuration option (Thanks @yoon)

## 0.6.12

  * Fix view_path options for renderer (Thanks @ivanvanderbyl and @route)
  * Only escape if data exists
  * Fix default object recognition for Rails 2.3.2
  * Adds `root_object` method on engine (Thanks @OliverLetterer)

## 0.6.11

  * Changes send to __send__ (Thanks @alindeman)
  * Change object/collection checks to :map instead of :each
  * Adds support for auto-escaping attribute configuration (Thanks @databyte)
  * Adds support for configuration of view_paths (Thanks @ivanvanderbyl)
  * Fix issue with helpers caching check

## 0.6.10

  * Fixes expected behavior with nil and collection keyword
  * Fixes multi_json to support newer form syntax (Thanks @rajatvig)

## 0.6.9

  * Adds support for generic template rendering (Thanks @ivanvanderbyl)
  * Allow cache to be called with an explicit key (Thanks @databyte)

## 0.6.8

  * Fix Rails 3 resolution on Ruby < 1.9.2

## 0.6.7

  * Fix format to default to json in the event that it is a 'hash' (Thanks @databyte)
  * Support using cache keys within extended templates (Thanks @databyte)

## 0.6.6

  * Even more improvements to Rails template resolution (Thanks @databyte)
  * Added fixture integration tests for rendering rabl inline from html (Thanks @databyte)
  * Added useful note to README about Padrino (Thanks @simonc)

## 0.6.5

  * Fixed issue with multi_json version use ~> 1.0 (Thanks @sferik)

## 0.6.4

 * Further improvements to template path resolution for Rails (Thanks @radar)
 * Change multi_json to be > 1.1.0 to support 1.2.0 with Oj support (Thanks @jherdman)

## 0.6.3

 * Adds Rails 3.2 Integration Test
 * Much improved Rails template path resolution

## 0.6.2

  * Adds template caching support for Rails (Thanks @databyte)

## 0.6.1

  * Upgrade dependency to multi_json 1.1.0 (Thanks @geronimo)

## 0.6.0

 * Change engine to only instantiate one builder when rendering a collection
 * Alias to\_msgpack to to\_mpac
 * Cache template sources for faster partial lookups (thanks @cj)
 * Adds BSON format support (thanks @Antiarchitect)
 * Use template lookup mechanism to find templates in Rails 3 (thanks @blakewatters)
 * Adds a 'object_root' option to collection (thanks @blakewatters)
 * Adds a 'root_name' option to collection
 * Adds PList format support (thanks @alzeih)
 * Fixes infinite recursion in edge case calculating object root name
 * Fixes issue with nameless node that has an array result
 * Adds support for `object_root => false` (Thanks @Lytol)

## 0.5.4

 * Ensure ActionView is defined before registering Rails template handler (thanks cj)

## 0.5.2-0.5.3

 * Add better support for conditionals for child (thanks gregory)
 * Fix issue introduced with 'node' and properly clear options (thanks joshbuddy)

## 0.5.1

 * Use respond\_to? instead of checking Enumerable for is\_object
 * Performance optimization (thanks Eric Allen)

## 0.5.0

 * Adds comprehensive fixture suite (padrino,rails2,rails3,sinatra)
 * Travis CI Integration Testing
 * Cleanup json configuration and related tests (Thanks mschulkind)
 * Adds CHANGELOG to track changes
 * Adds optional MessagePack format support (thanks byu)
 * Explicit requires for ActiveSupport now in gemspec and lib
 * Adds template support for regular (non-ORM) ruby objects (thanks plukevdh)
 * Fixes bug with the child root not properly appearing in all cases
 * Better stack traces by tracking source location in instance_eval (thanks skade)
 * Fix issue with controller object detection failing in namespaces (thanks alunny)
 * Fix ruby -w warnings (thanks achiu)
 * Better partial implementation which passes options
 * Better fetch_source implementation for Padrino (thanks skade)
 * Better fetch_source implementation for Rails
 * Added fetch_source implementation for Sinatra
 * Lots of test refactorings / cleanup / improvement
 * Code block name is now optional [Thanks brentmurphy]

## 0.3.0

 * Use multi_json to handle JSON encoding (Thanks kossnocorp)
 * Fixes unit tests with hash order on 1.8.7

## 0.2.8

 * Fixes Rails 3.1 Compatibility (Thanks skyeagle)
 * Fixes Ruby 1.8.6 Compatibility (Thanks Don)
 * Adds much better riot unit testing (Thanks Achiu)
