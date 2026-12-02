    ("rugsteun", {source_override() == "rugsteun" and backup_radio_connected()}, backup_radio),
    ("rugsteun", {auto() and primary_source == "1" and backup_radio_connected()}, backup_radio),
    ("rugsteun", {auto() and primary_source == "2" and backup_radio_connected()}, backup_radio),
    ("primer", {auto() and primary_source == "2" and radio_connected()}, radio),
