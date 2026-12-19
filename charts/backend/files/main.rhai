fn subgraph_service(service, subgraph) {
  service.map_request(Fn("apply_verified_identity"));
}

fn ctx_string(context, key) {
  let val = context[key];
  if val == () {
    return "";
  }
  return val.to_string();
}

fn apply_verified_identity(request) {
  // 1. ZAWSZE wycinamy wszelkie zewnętrzne nagłówki tożsamości od klienta (anti-spoofing)
  if request.subgraph.headers.contains("x-user-id") {
    request.subgraph.headers.remove("x-user-id");
  }
  if request.subgraph.headers.contains("x-actor-id") {
    request.subgraph.headers.remove("x-actor-id");
  }
  if request.subgraph.headers.contains("x-entity-type") {
    request.subgraph.headers.remove("x-entity-type");
  }
  if request.subgraph.headers.contains("x-original-user-id") {
    request.subgraph.headers.remove("x-original-user-id");
  }

  // 2. Odczytujemy wyłącznie zweryfikowane pola wstawione przez JwtAuthPlugin (Rust)
  let sub = ctx_string(request.context, "verified_user_id");
  if sub == "" {
    // Żądanie anonimowe (brak JWT) -> brak jakichkolwiek nagłówków tożsamości
    return;
  }

  let entity_type = ctx_string(request.context, "verified_entity_type");
  let page_id = ctx_string(request.context, "verified_page_id");

  // 3. Tryb Strony (Page) - wyłącznie na podstawie podpisanych claimów w JWT
  if entity_type == "PAGE" || page_id != "" {
    let effective_actor = if page_id != "" { page_id } else { sub };
    request.subgraph.headers["x-user-id"] = effective_actor;
    request.subgraph.headers["x-actor-id"] = effective_actor;
    request.subgraph.headers["x-entity-type"] = "PAGE";
    request.subgraph.headers["x-original-user-id"] = sub;
    return;
  }

  // 4. Standardowa tożsamość użytkownika (USER)
  request.subgraph.headers["x-user-id"] = sub;
  request.subgraph.headers["x-actor-id"] = sub;
  request.subgraph.headers["x-entity-type"] = "USER";
}