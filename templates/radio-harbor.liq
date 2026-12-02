
# Ateljee (direk, oor die privaat lyn)
#
# BUTTM in die ateljee stuur as Icecast-bron na hierdie harbor
# (http://<sender>:<poort>/ateljee, gebruiker "source"). Gekoppel en nie
# stil nie = op-lug bo die hoofstroom; ontkoppel of stil = val terug na
# die hoofstroom (radio.co). Die poort is net vir die ateljee en NetBird
# oop (sien harbor-firewall.sh).

studio_harbor_port = __STUDIO_HARBOR_PORT__

# Sien radio.liq se opmerking by radio_connected hierbo.
studio_connected = ref(false)

studio =
  # Dieselfde stilte- en klok-hantering as die hoofstroom (sien daar).
  blank.strip(
    max_blank=silence_threshold,
    buffer.adaptative(
      fallible=true,
      reset=true,
      buffer=stream_buffer_max / 2.,
      limit=1.01,
      averaging=120.,
      max=stream_buffer_max,
      input.harbor(
        id="studio_input",
        # Verstek 12s vooraf-buffer bo-op buffer.adaptative = ~17s ekstra
        # vertraging en oorname. Oor die privaat LAN is 2s genoeg.
        buffer=2.,
        max=5.,
        port=studio_harbor_port,
        password="__STUDIO_HARBOR_PASSWORD__",
        on_connect=(fun (headers) -> studio_connected := true),
        on_disconnect={studio_connected := false},
        "ateljee"
      )
    )
  )
