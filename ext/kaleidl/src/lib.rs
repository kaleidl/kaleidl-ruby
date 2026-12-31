//! kaleidl_ruby — the magnus Ruby extension for the kaleidl engine.
//!
//! A thin FFI shell over the [`kaleidl`] core crate: every behavior
//! (profile loading, tree walking, template rendering, sequence
//! evaluation) comes from the core — this crate only converts between
//! Ruby values and the core's data model, and raises the core's typed
//! errors as `Kaleidl::Error` / `Kaleidl::ParseError` /
//! `Kaleidl::ResolutionError` / `Kaleidl::SequenceExhaustedError`. It
//! exposes the module `Kaleidl::Native`:
//!
//! - `Kaleidl::Native.load_profile(path)` / `.load_yaml(source)` /
//!   `.load_lml(source)` → a `Kaleidl::Profile` whose `instances` are
//!   `Kaleidl::Instance` records (`name`, `type`, `properties`) — the
//!   typed profile the resolved style carries.
//! - `Kaleidl::Native::Engine.label(profile, tree, labels = nil)` → a
//!   Hash mapping element id → `Kaleidl::Label` (`value`, `reference`,
//!   `hierarchical`, `sequence_value`, `position`, `labeller_id`,
//!   `anchor`; nilable fields are nil), where `profile` is a
//!   `Kaleidl::Profile` (a loader Hash is still accepted) and the tree
//!   is
//!   `{ "id" =>, "type" =>, "context" =>, "number" =>, "children" => [ ... ] }`
//!   (`"number"` is optional: an explicit sequence value, such as an
//!   author's "3bis", that takes no counter position).
//! - `Kaleidl::Native::Engine.label_report(profile, tree, labels = nil)`
//!   → the error-tolerant labeling run (kaleidl/kaleidl-rs#136): a Hash
//!   `{ "labels" =>, "anchors" =>, "errors" => }` — the labels that
//!   rendered keyed by element id, their document-unique anchors keyed
//!   by element id, and the per-element failures in document order as
//!   `{ "element" => id-or-nil, "code" =>, "message" => }` Hashes.
//! - `Kaleidl::Native::Session#anchors_by_element_id` → the anchors of
//!   the last labeling (or relabel) run keyed by element id.
//! - `Kaleidl::Native.lint_document(tree)` → the document-lint findings
//!   of a content tree (no profile needed) as an Array of Hashes —
//!   `code`, `severity`, `element` (nil when the finding names none)
//!   and `message` — in depth-first pre-order.
//! - `Kaleidl::Native.sequence_value(sequence_name_or_spec, position,
//!   lookup_hash = nil)` → the rendered sequence value; a String names
//!   a sequence (resolved through `lookup_hash` — the profile-declared
//!   sequence specs — then the builtin MN 112 registry), a Hash is the
//!   spec itself (`{ "type" =>, "properties" => }`).
//! - `Kaleidl::Native.profile_to_lml(profile)` → the canonical LML
//!   document for a `Kaleidl::Profile` (or loader Hash):
//!   `instance Name < Type { ... }` headers, `ref:(Name)` references,
//!   quoted strings, integers, arrays, inline blocks and prose
//!   `definition` blocks (the inverse of `load_lml`).
//! - `Kaleidl::Native.lookup_sequence(name)` → the builtin MN 112
//!   sequence spec Hash, or nil.
//! - `Kaleidl::Native.version` → the extension's version.
//!
//! Ported wholesale from the bindings this repo replaces (the removed
//! `bindings/ruby/ext/kaleidl_ruby` in kaleidl/kaleidl-rs history); the
//! only change is the core dependency, now a pinned git rev.

use magnus::{
    function, kwargs, method, prelude::*, r_hash::ForEach, scan_args::scan_args,
    try_convert::TryConvert, Error, ExceptionClass, IntoValue, RArray, RHash, Ruby, Value,
};
use serde_json::Value as Json;
use std::cell::RefCell;
use std::collections::HashMap;

use kaleidl::{
    builtin_sequence, lint_document as core_lint_document,
    sequence_value as core_sequence_value, Element, Engine, Instance, Label, Profile,
};

/// The Ruby exception class `Kaleidl::<name>` (defined in `init`).
fn error_class(ruby: &Ruby, name: &str) -> ExceptionClass {
    let Ok(module) = ruby.define_module("Kaleidl") else {
        return ruby.exception_runtime_error();
    };
    module
        .const_get::<_, ExceptionClass>(name)
        .unwrap_or_else(|_| ruby.exception_runtime_error())
}

/// An adapter-level failure (bad argument shape): the base `Kaleidl::Error`.
fn engine_error(ruby: &Ruby, message: impl std::fmt::Display) -> Error {
    Error::new(error_class(ruby, "Error"), message.to_string())
}

/// Map the core's typed failure onto the Ruby error hierarchy —
/// `Kaleidl::ParseError`, `Kaleidl::ResolutionError`,
/// `Kaleidl::SequenceExhaustedError`, or the base `Kaleidl::Error` for
/// `Error::Other`.
fn core_error(ruby: &Ruby, err: kaleidl::Error) -> Error {
    let class_name = match &err {
        kaleidl::Error::Parse(_) => "ParseError",
        kaleidl::Error::Resolution(_) => "ResolutionError",
        kaleidl::Error::SequenceExhausted(_) => "SequenceExhaustedError",
        kaleidl::Error::Other(_) => "Error",
        // Error is #[non_exhaustive] (kaleidl/kaleidl-rs#98): a failure
        // kind added upstream maps to the gem's base class.
        _ => "Error",
    };
    Error::new(error_class(ruby, class_name), err.to_string())
}

fn required_field(ruby: &Ruby, hash: RHash, key: &str, what: &str) -> Result<Value, Error> {
    hash.get(key).ok_or_else(|| {
        engine_error(ruby, format!("{what} requires the {key:?} field"))
    })
}

fn string_field(hash: RHash, key: &str) -> Result<String, Error> {
    match hash.get(key) {
        Some(value) if !value.is_nil() => String::try_convert(value),
        _ => Ok(String::new()),
    }
}

fn optional_string_field(hash: RHash, key: &str) -> Result<Option<String>, Error> {
    match hash.get(key) {
        Some(value) if !value.is_nil() => String::try_convert(value).map(Some),
        _ => Ok(None),
    }
}

// serde_json::Value → Ruby. Properties travel through this so profile
// instance data keeps its shape (nested hashes, arrays, numbers).
fn json_to_ruby(ruby: &Ruby, value: &Json) -> Result<Value, Error> {
    Ok(match value {
        Json::Null => ruby.qnil().into_value_with(ruby),
        Json::Bool(b) => b.into_value_with(ruby),
        Json::Number(number) => {
            if let Some(i) = number.as_i64() {
                i.into_value_with(ruby)
            } else if let Some(u) = number.as_u64() {
                (u.min(i64::MAX as u64) as i64).into_value_with(ruby)
            } else {
                number.as_f64().into_value_with(ruby)
            }
        }
        Json::String(s) => s.as_str().into_value_with(ruby),
        Json::Array(items) => {
            let array = ruby.ary_new();
            for item in items {
                array.push(json_to_ruby(ruby, item)?)?;
            }
            array.as_value()
        }
        Json::Object(map) => {
            let out = ruby.hash_new();
            for (key, item) in map {
                out.aset(key.as_str(), json_to_ruby(ruby, item)?)?;
            }
            out.as_value()
        }
    })
}

// Ruby → serde_json::Value, with exact type checks (Ruby truthiness
// would turn any non-nil value into `true`).
fn ruby_to_json(ruby: &Ruby, value: Value) -> Result<Json, Error> {
    if value.is_nil() {
        return Ok(Json::Null);
    }
    if value.is_kind_of(ruby.class_true_class()) {
        return Ok(Json::Bool(true));
    }
    if value.is_kind_of(ruby.class_false_class()) {
        return Ok(Json::Bool(false));
    }
    if value.is_kind_of(ruby.class_integer()) {
        let n: i64 = TryConvert::try_convert(value)?;
        return Ok(Json::Number(n.into()));
    }
    if value.is_kind_of(ruby.class_float()) {
        let f: f64 = TryConvert::try_convert(value)?;
        return serde_json::Number::from_f64(f)
            .map(Json::Number)
            .ok_or_else(|| engine_error(ruby, "float is not representable as JSON"));
    }
    if value.is_kind_of(ruby.class_string()) {
        return Ok(Json::String(String::try_convert(value)?));
    }
    if let Ok(array) = RArray::try_convert(value) {
        let mut items = Vec::with_capacity(array.len());
        for index in 0..array.len() {
            let item: Value = array.entry(index as isize)?;
            items.push(ruby_to_json(ruby, item)?);
        }
        return Ok(Json::Array(items));
    }
    if let Ok(hash) = RHash::try_convert(value) {
        return hash_to_json(ruby, hash);
    }
    Err(engine_error(
        ruby,
        "value is not representable as JSON profile data",
    ))
}

fn hash_to_json(ruby: &Ruby, hash: RHash) -> Result<Json, Error> {
    let mut map = serde_json::Map::new();
    hash.foreach(|key: Value, value: Value| -> Result<ForEach, Error> {
        let key: String = String::try_convert(key)?;
        map.insert(key, ruby_to_json(ruby, value)?);
        Ok(ForEach::Continue)
    })?;
    Ok(Json::Object(map))
}

fn profile_to_ruby(ruby: &Ruby, profile: &Profile) -> Result<Value, Error> {
    let module = ruby.define_module("Kaleidl")?;
    let instance_class: Value = module.const_get("Instance")?;
    let instances = ruby.ary_new();
    for instance in &profile.instances {
        let properties = json_to_ruby(ruby, &instance.properties)?;
        let entry: Value = instance_class.funcall(
            "new",
            (kwargs!(
                ruby,
                "name" => instance.name.as_str(),
                "type" => instance.instance_type.as_str(),
                "properties" => properties
            ),),
        )?;
        instances.push(entry)?;
    }
    let profile_class: Value = module.const_get("Profile")?;
    profile_class.funcall("new", (instances,))
}

/// Reads the engine's profile argument: a typed `Kaleidl::Profile` (the
/// loaders' return value) through its typed accessors, or a legacy loader
/// Hash `{ "instances" => [...] }`.
fn profile_from_value(ruby: &Ruby, value: Value) -> Result<Profile, Error> {
    if let Ok(hash) = RHash::try_convert(value) {
        return profile_from_hash(ruby, hash);
    }
    let instances_val: Value = value.funcall("instances", ())?;
    let array = RArray::try_convert(instances_val)
        .map_err(|_| engine_error(ruby, "profile instances must be an Array"))?;
    let mut list = Vec::with_capacity(array.len());
    for index in 0..array.len() {
        let entry: Value = array.entry(index as isize)?;
        let name: String = entry.funcall("name", ())?;
        let instance_type: String = entry.funcall("type", ())?;
        let properties_val: Value = entry.funcall("properties", ())?;
        let properties = if properties_val.is_nil() {
            Json::Null
        } else {
            ruby_to_json(ruby, properties_val)?
        };
        list.push(Instance {
            name,
            instance_type,
            properties,
        });
    }
    Ok(Profile { instances: list })
}

fn instance_from_hash(ruby: &Ruby, hash: RHash, what: &str) -> Result<Instance, Error> {
    Ok(Instance {
        name: string_field(hash, "name")?,
        instance_type: required_field(ruby, hash, "type", what)
            .and_then(String::try_convert)?,
        properties: match hash.get("properties") {
            Some(value) if !value.is_nil() => ruby_to_json(ruby, value)?,
            _ => Json::Null,
        },
    })
}

fn profile_from_hash(ruby: &Ruby, hash: RHash) -> Result<Profile, Error> {
    let instances = required_field(ruby, hash, "instances", "profile hash")?;
    let array = RArray::try_convert(instances)
        .map_err(|_| engine_error(ruby, "profile hash \"instances\" must be an Array"))?;
    let mut list = Vec::new();
    for index in 0..array.len() {
        let value: Value = array.entry(index as isize)?;
        let entry =
            RHash::try_convert(value).map_err(|_| {
                engine_error(ruby, "profile instance entries must be Hashes")
            })?;
        list.push(instance_from_hash(ruby, entry, "profile instance")?);
    }
    Ok(Profile { instances: list })
}

fn element_from_value(ruby: &Ruby, value: Value) -> Result<Element, Error> {
    if let Ok(hash) = RHash::try_convert(value) {
        return element_from_hash(ruby, hash);
    }
    let id_val: Value = value.funcall("id", ())?;
    let id: String = if id_val.is_nil() {
        String::new()
    } else {
        TryConvert::try_convert(id_val)?
    };
    let type_val: Value = value.funcall("type", ())?;
    let etype: String = if type_val.is_nil() {
        String::new()
    } else {
        TryConvert::try_convert(type_val)?
    };
    let context: Option<String> = TryConvert::try_convert(value.funcall::<_, _, Value>("context", ())?)?;
    let definition: Option<String> = TryConvert::try_convert(value.funcall::<_, _, Value>("definition", ())?)?;
    let number: Option<String> = TryConvert::try_convert(value.funcall::<_, _, Value>("number", ())?)?;
    let target: Option<String> = TryConvert::try_convert(value.funcall::<_, _, Value>("target", ())?)?;
    let children_val: Value = value.funcall("children", ())?;
    let mut parsed = Vec::new();
    if !children_val.is_nil() {
        let children = RArray::try_convert(children_val)
            .map_err(|_| engine_error(ruby, "element children must be an Array"))?;
        parsed.reserve(children.len());
        for index in 0..children.len() {
            let child: Value = children.entry(index as isize)?;
            parsed.push(element_from_value(ruby, child)?);
        }
    }
    Ok(Element {
        id,
        etype,
        context,
        definition,
        number,
        target,
        children: parsed,
    })
}

fn element_from_hash(ruby: &Ruby, hash: RHash) -> Result<Element, Error> {
    let children = match hash.get("children") {
        Some(value) if !value.is_nil() => RArray::try_convert(value)
            .map_err(|_| engine_error(ruby, "element \"children\" must be an Array"))?,
        _ => return Ok(Element {
            id: string_field(hash, "id")?,
            etype: string_field(hash, "type")?,
            context: optional_string_field(hash, "context")?,
            definition: optional_string_field(hash, "definition")?,
            number: optional_string_field(hash, "number")?,
            target: optional_string_field(hash, "target")?,
            children: Vec::new(),
        }),
    };
    let mut parsed = Vec::with_capacity(children.len());
    for index in 0..children.len() {
        let value: Value = children.entry(index as isize)?;
        parsed.push(element_from_value(ruby, value)?);
    }
    Ok(Element {
        id: string_field(hash, "id")?,
        etype: string_field(hash, "type")?,
        context: optional_string_field(hash, "context")?,
        definition: optional_string_field(hash, "definition")?,
        number: optional_string_field(hash, "number")?,
        target: optional_string_field(hash, "target")?,
        children: parsed,
    })
}

fn label_to_ruby(ruby: &Ruby, label: &Label, label_class: Value) -> Result<Value, Error> {
    label_class.funcall(
        "new",
        (kwargs!(
            ruby,
            "value" => label.value.as_str(),
            "reference" => label.reference.as_str(),
            "hierarchical" => label.hierarchical.as_deref(),
            "sequence_value" => label.sequence_value.as_deref(),
            "position" => label.position,
            "labeller_id" => label.labeller_id.as_deref(),
            "anchor" => label.anchor.as_deref()
        ),),
    )
}

// A sequence spec JSON (`{ "type": ..., "properties": ... }` — as
// carried in the profile hash) back into the core's Instance model.
fn sequence_spec_to_instance(ruby: &Ruby, spec: &Json) -> Result<Instance, Error> {
    let object = spec.as_object().ok_or_else(|| {
        engine_error(ruby, "sequence spec must be a Hash")
    })?;
    let instance_type = object
        .get("type")
        .and_then(Json::as_str)
        .ok_or_else(|| engine_error(ruby, "sequence spec requires a \"type\""))?;
    Ok(Instance {
        name: object
            .get("name")
            .and_then(Json::as_str)
            .unwrap_or_default()
            .to_string(),
        instance_type: instance_type.to_string(),
        properties: object
            .get("properties")
            .cloned()
            .unwrap_or(Json::Null),
    })
}

// Resolve a sequence by name: the lookup map (the profile-declared
// sequence specs) first, then the builtin MN 112 registry.
fn resolve_sequence(
    ruby: &Ruby,
    name: &str,
    lookup: Option<&HashMap<String, Json>>,
) -> Result<Instance, Error> {
    if let Some(map) = lookup {
        if let Some(spec) = map.get(name) {
            return sequence_spec_to_instance(ruby, spec);
        }
    }
    builtin_sequence(name).ok_or_else(|| {
        Error::new(
            error_class(ruby, "ResolutionError"),
            format!("undefined sequence: {name:?}"),
        )
    })
}

// The lookup hash (sequence name → spec Hash) into the JSON map the
// base-sequence resolver consults.
fn lookup_map_from_ruby(
    ruby: &Ruby,
    lookup: Option<RHash>,
) -> Result<Option<HashMap<String, Json>>, Error> {
    match lookup {
        None => Ok(None),
        Some(hash) => {
            let mut map = HashMap::new();
            hash.foreach(|key: Value, value: Value| -> Result<ForEach, Error> {
                let key: String = String::try_convert(key)?;
                map.insert(key, ruby_to_json(ruby, value)?);
                Ok(ForEach::Continue)
            })?;
            Ok(Some(map))
        }
    }
}

pub fn load_profile(ruby: &Ruby, path: String) -> Result<Value, Error> {
    let profile = kaleidl::load_profile(&path).map_err(|err| core_error(ruby, err))?;
    profile_to_ruby(ruby, &profile)
}

pub fn load_yaml(ruby: &Ruby, source: String) -> Result<Value, Error> {
    let profile = kaleidl::load_yaml(&source).map_err(|err| core_error(ruby, err))?;
    profile_to_ruby(ruby, &profile)
}

pub fn load_lml(ruby: &Ruby, source: String) -> Result<Value, Error> {
    let profile = kaleidl::load_lml(&source)
        .map_err(|err| core_error(ruby, kaleidl::Error::from(err)))?;
    profile_to_ruby(ruby, &profile)
}

pub fn profile_to_lml(ruby: &Ruby, profile_value: Value) -> Result<String, Error> {
    let profile = profile_from_value(ruby, profile_value)?;
    kaleidl::profile_to_lml(&profile).map_err(|err| core_error(ruby, err))
}

// The compiled-profile form (kaleidl/kaleidl-rs#86): the core writes
// the envelope, so the bytes are the core bin's; the core validates on
// load, so a foreign schema tag or an unresolved reference is refused
// here exactly as in Rust.
pub fn profile_to_compiled(ruby: &Ruby, profile_value: Value) -> Result<String, Error> {
    let profile = profile_from_value(ruby, profile_value)?;
    let bytes = kaleidl::profile_to_compiled(&profile).map_err(|err| core_error(ruby, err))?;
    // The envelope is JSON text: hand Ruby a UTF-8 String, not bytes.
    String::from_utf8(bytes).map_err(|err| {
        Error::new(
            error_class(ruby, "ParseError"),
            format!("compiled profile write failed: {err}"),
        )
    })
}

pub fn load_profile_compiled(ruby: &Ruby, source: String) -> Result<Value, Error> {
    let profile =
        kaleidl::load_profile_compiled(source.as_bytes()).map_err(|err| core_error(ruby, err))?;
    profile_to_ruby(ruby, &profile)
}

pub fn label(
    ruby: &Ruby,
    profile_value: Value,
    tree: Value,
    labels: Option<RHash>,
) -> Result<RHash, Error> {
    let profile = profile_from_value(ruby, profile_value)?;
    let tree = element_from_value(ruby, tree)?;
    let labels_map: HashMap<String, String> = match labels {
        None => HashMap::new(),
        Some(hash) => hash.to_hash_map().map_err(|err| engine_error(ruby, err))?,
    };
    let mut engine =
        Engine::new(profile, labels_map).map_err(|err| core_error(ruby, err))?;
    engine
        .label(&tree)
        .map_err(|err| core_error(ruby, err))?;
    labels_map_to_ruby(ruby, engine.result().labels_by_element_id())
}

// Element id → `Kaleidl::Label` for a core labels map.
fn labels_map_to_ruby(
    ruby: &Ruby,
    labels: &HashMap<String, Label>,
) -> Result<RHash, Error> {
    let module = ruby.define_module("Kaleidl")?;
    let label_class: Value = module.const_get("Label")?;
    let out = ruby.hash_new();
    for (id, label) in labels {
        out.aset(id.as_str(), label_to_ruby(ruby, label, label_class)?)?;
    }
    Ok(out)
}

// Element id → anchor string for a core anchors map.
fn anchors_map_to_ruby(
    ruby: &Ruby,
    anchors: &HashMap<String, String>,
) -> Result<RHash, Error> {
    let out = ruby.hash_new();
    for (id, anchor) in anchors {
        out.aset(id.as_str(), anchor.as_str())?;
    }
    Ok(out)
}

// `Engine.label_report(profile, tree, labels = nil)` — the
// error-tolerant labeling run (kaleidl/kaleidl-rs#136): the labels that
// rendered, their anchors and the per-element failures, all keyed as
// the core's the same way `label`'s result is.
pub fn label_report(
    ruby: &Ruby,
    profile_value: Value,
    tree: Value,
    labels: Option<RHash>,
) -> Result<RHash, Error> {
    let profile = profile_from_value(ruby, profile_value)?;
    let tree = element_from_value(ruby, tree)?;
    let labels_map: HashMap<String, String> = match labels {
        None => HashMap::new(),
        Some(hash) => hash.to_hash_map().map_err(|err| engine_error(ruby, err))?,
    };
    let mut engine =
        Engine::new(profile, labels_map).map_err(|err| core_error(ruby, err))?;
    let report = engine.label_report(&tree);
    let out = ruby.hash_new();
    out.aset(
        "labels",
        labels_map_to_ruby(ruby, report.result.labels_by_element_id())?,
    )?;
    out.aset(
        "anchors",
        anchors_map_to_ruby(ruby, report.result.anchors_by_element_id())?,
    )?;
    let errors = ruby.ary_new();
    for error in &report.errors {
        let hash = ruby.hash_new();
        match &error.element {
            Some(element) => hash.aset("element", element.as_str())?,
            None => hash.aset("element", ruby.qnil())?,
        }
        hash.aset("code", error.code.as_str())?;
        hash.aset("message", error.message.as_str())?;
        errors.push(hash)?;
    }
    out.aset("errors", errors)?;
    Ok(out)
}

// `Engine.label_report` — Ruby arity with the optional labels dictionary,
// like `Engine.label`.
fn label_report_scan_args(ruby: &Ruby, args: &[Value]) -> Result<RHash, Error> {
    let args =
        scan_args::<(Value, Value), (Option<RHash>,), (), (), (), ()>(args)?;
    let (profile, tree) = args.required;
    let (labels,) = args.optional;
    label_report(ruby, profile, tree, labels)
}

/// The child-index path a relabel takes: an Array of non-negative
/// Integers from the tree root.
fn path_from_value(ruby: &Ruby, value: Value) -> Result<Vec<usize>, Error> {
    let array = RArray::try_convert(value).map_err(|_| {
        engine_error(ruby, "relabel path must be an Array of child indices")
    })?;
    let mut path = Vec::with_capacity(array.len());
    for index in 0..array.len() {
        let item: Value = array.entry(index as isize)?;
        let child: i64 = TryConvert::try_convert(item).map_err(|_| {
            engine_error(ruby, "relabel path must be an Array of child indices")
        })?;
        if child < 0 {
            return Err(engine_error(
                ruby,
                "relabel path indices must not be negative",
            ));
        }
        path.push(child as usize);
    }
    Ok(path)
}

/// The stateful relabel session (kaleidl/kaleidl-rs#91): a
/// `Kaleidl::Native::Session` wraps the core's `Session` — the engine
/// plus the tree it labeled, kept alive — so `relabel(path, subtree)`
/// splices a replacement subtree in and `labels_by_element_id`
/// reflects the edited document.
#[magnus::wrap(class = "Kaleidl::Native::Session", free_immediately, size)]
struct NativeSession {
    inner: RefCell<kaleidl::Session>,
}

impl NativeSession {
    fn create(
        ruby: &Ruby,
        profile: Value,
        tree: Value,
        labels: Option<RHash>,
    ) -> Result<NativeSession, Error> {
        let profile = profile_from_value(ruby, profile)?;
        let tree = element_from_value(ruby, tree)?;
        let labels_map: HashMap<String, String> = match labels {
            None => HashMap::new(),
            Some(hash) => hash.to_hash_map().map_err(|err| engine_error(ruby, err))?,
        };
        let session = kaleidl::Session::label(profile, labels_map, tree)
            .map_err(|err| core_error(ruby, err))?;
        Ok(NativeSession {
            inner: RefCell::new(session),
        })
    }

    fn relabel(
        ruby: &Ruby,
        this: &NativeSession,
        path: Value,
        subtree: Value,
    ) -> Result<(), Error> {
        let path = path_from_value(ruby, path)?;
        let subtree = element_from_value(ruby, subtree)?;
        this.inner
            .borrow_mut()
            .relabel(&path, subtree)
            .map_err(|err| core_error(ruby, err))
    }

    fn labels_by_element_id(ruby: &Ruby, this: &NativeSession) -> Result<RHash, Error> {
        labels_map_to_ruby(ruby, this.inner.borrow().result().labels_by_element_id())
    }

    fn anchors_by_element_id(ruby: &Ruby, this: &NativeSession) -> Result<RHash, Error> {
        anchors_map_to_ruby(ruby, this.inner.borrow().result().anchors_by_element_id())
    }
}

// `Engine.label(profile, tree, labels = nil)` — Ruby arity with the
// optional labels dictionary. `profile` is a `Kaleidl::Profile` (or a
// loader Hash); the tree is a Hash (the JSON document shape) or a
// `Kaleidl::ContentElement` instance.
fn label_scan_args(ruby: &Ruby, args: &[Value]) -> Result<RHash, Error> {
    let args =
        scan_args::<(Value, Value), (Option<RHash>,), (), (), (), ()>(args)?;
    let (profile, tree) = args.required;
    let (labels,) = args.optional;
    label(ruby, profile, tree, labels)
}

/// The profile lint (kaleidl/kaleidl-rs#101): `kaleidl::lint`'s findings
/// as an Array of Hashes — `code`, `severity` ("error" / "warning"),
/// `instance` (nil when the finding names none) and `message`, most
/// severe first.
pub fn lint(ruby: &Ruby, profile_value: Value) -> Result<Value, Error> {
    let profile = profile_from_value(ruby, profile_value)?;
    let findings = kaleidl::lint(&profile);
    let out = ruby.ary_new();
    for finding in findings {
        let hash = ruby.hash_new();
        hash.aset("code", finding.code)?;
        hash.aset("severity", finding.severity)?;
        match finding.instance {
            Some(name) => hash.aset("instance", name)?,
            None => hash.aset("instance", ruby.qnil())?,
        }
        hash.aset("message", finding.message)?;
        out.push(hash)?;
    }
    Ok(out.as_value())
}

/// The document lint (kaleidl/kaleidl-rs#136): `kaleidl::lint_document`'s
/// findings as an Array of Hashes — `code`, `severity` ("error" /
/// "warning"), `element` (the element id, nil when the finding names
/// none) and `message`, in depth-first pre-order.
pub fn lint_document(ruby: &Ruby, tree: Value) -> Result<Value, Error> {
    let tree = element_from_value(ruby, tree)?;
    let findings = core_lint_document(&tree);
    let out = ruby.ary_new();
    for finding in findings {
        let hash = ruby.hash_new();
        hash.aset("code", finding.code)?;
        hash.aset("severity", finding.severity)?;
        match finding.element {
            Some(element) => hash.aset("element", element)?,
            None => hash.aset("element", ruby.qnil())?,
        }
        hash.aset("message", finding.message)?;
        out.push(hash)?;
    }
    Ok(out.as_value())
}

pub fn sequence_value(
    ruby: &Ruby,
    sequence: Value,
    position: usize,
    lookup: Option<RHash>,
) -> Result<String, Error> {
    let lookup_map = lookup_map_from_ruby(ruby, lookup)?;
    let instance = match String::try_convert(sequence) {
        Ok(name) => resolve_sequence(ruby, &name, lookup_map.as_ref())?,
        Err(_) => {
            let spec_hash = RHash::try_convert(sequence)
                .map_err(|_| {
                    engine_error(
                        ruby,
                        "sequence must be a name String or a spec Hash",
                    )
                })?;
            let spec = hash_to_json(ruby, spec_hash)?;
            sequence_spec_to_instance(ruby, &spec)?
        }
    };
    let lookup_fn = |name: &str| -> Option<Instance> {
        lookup_map
            .as_ref()
            .and_then(|map| map.get(name))
            .and_then(|spec| sequence_spec_to_instance(ruby, spec).ok())
            .or_else(|| builtin_sequence(name))
    };
    core_sequence_value(&instance, position, Some(&lookup_fn))
        .map_err(|err| core_error(ruby, err))
}

pub fn lookup_sequence(ruby: &Ruby, name: String) -> Result<Option<RHash>, Error> {
    match builtin_sequence(&name) {
        None => Ok(None),
        Some(instance) => {
            let out = ruby.hash_new();
            out.aset("name", instance.name.as_str())?;
            out.aset("type", instance.instance_type.as_str())?;
            out.aset("properties", json_to_ruby(ruby, &instance.properties)?)?;
            Ok(Some(out))
        }
    }
}

pub fn version() -> String {
    env!("CARGO_PKG_VERSION").to_string()
}

/// Registers the `Kaleidl::Native` module (called by Ruby when the
/// extension loads; the gem's `lib/kaleidl.rb` requires the built
/// cdylib).
#[magnus::init]
pub fn init(ruby: &Ruby) -> Result<(), Error> {
    // Ractor safety: the extension holds no process-global mutable state
    // (every call works on its arguments and the core's pure functions),
    // so mark it ractor-safe before any method is defined — the flag
    // applies to the method definitions that follow it.
    unsafe {
        rb_sys::rb_ext_ractor_safe(true);
    }

    let kaleidl_module = ruby.define_module("Kaleidl")?;
    let error = kaleidl_module.define_error("Error", ruby.exception_standard_error())?;
    kaleidl_module.define_error("ParseError", error)?;
    kaleidl_module.define_error("ResolutionError", error)?;
    kaleidl_module.define_error("SequenceExhaustedError", error)?;
    let native = kaleidl_module.define_module("Native")?;

    native.define_module_function("load_profile", function!(load_profile, 1))?;
    native.define_module_function("load_yaml", function!(load_yaml, 1))?;
    native.define_module_function("load_lml", function!(load_lml, 1))?;
    native.define_module_function("profile_to_lml", function!(profile_to_lml, 1))?;
    native.define_module_function("profile_to_compiled", function!(profile_to_compiled, 1))?;
    native.define_module_function("load_profile_compiled", function!(load_profile_compiled, 1))?;
    native.define_module_function("sequence_value", function!(sequence_value, 3))?;
    native.define_module_function("lookup_sequence", function!(lookup_sequence, 1))?;
    native.define_module_function("version", function!(version, 0))?;
    native.define_module_function("lint", function!(lint, 1))?;
    native.define_module_function("lint_document", function!(lint_document, 1))?;

    let engine = native.define_module("Engine")?;
    engine.define_module_function("label", function!(label_scan_args, -1))?;
    engine.define_module_function("label_report", function!(label_report_scan_args, -1))?;

    let session = native.define_class("Session", ruby.class_object())?;
    session.define_singleton_method("new", function!(NativeSession::create, 3))?;
    session.define_method("relabel", method!(NativeSession::relabel, 2))?;
    session.define_method(
        "labels_by_element_id",
        method!(NativeSession::labels_by_element_id, 0),
    )?;
    session.define_method(
        "anchors_by_element_id",
        method!(NativeSession::anchors_by_element_id, 0),
    )?;

    Ok(())
}
