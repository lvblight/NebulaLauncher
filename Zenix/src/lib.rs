use menyoo_plugin_sdk::{PluginContext, STATUS_APPLIED, STATUS_QUEUED, define_menyoo_plugin};
use serde::Deserialize;
use std::collections::BTreeMap;
use std::path::PathBuf;
use std::time::{SystemTime, UNIX_EPOCH};

const MAX_VEHICLES: usize = 48;
const MAX_CHARACTERS: usize = 48;
const MAX_WEAPONS: usize = 32;

#[derive(Debug, Deserialize, Default)]
struct Catalog {
    #[serde(default)]
    api_version: u32,
    #[serde(default)]
    mode: String,
    #[serde(default)]
    features: Vec<Capability>,
    #[serde(default)]
    actions: Vec<Capability>,
}

#[derive(Clone, Debug, Deserialize, Default)]
struct Capability {
    #[serde(default)]
    id: String,
    #[serde(default)]
    kind: String,
    #[serde(default)]
    arg_type: Option<String>,
    #[serde(default)]
    min: Option<f64>,
    #[serde(default)]
    max: Option<f64>,
    #[serde(default)]
    available_in_mode: bool,
}

#[derive(Debug, Deserialize, Default)]
struct NameDatabase {
    #[serde(default)]
    peds: BTreeMap<String, PedEntry>,
    #[serde(default)]
    vehicles: BTreeMap<String, String>,
    #[serde(default)]
    weapons: BTreeMap<String, String>,
}

#[derive(Clone, Debug, Deserialize, Default)]
struct PedEntry {
    #[serde(default)]
    model: String,
    #[serde(default)]
    name: String,
    #[serde(default)]
    category: String,
}

fn read_catalog(ctx: PluginContext) -> Option<Catalog> {
    if !ctx.has_v5() {
        return None;
    }
    let raw = ctx.list_trainer_capabilities();
    serde_json::from_str::<Catalog>(&raw).ok()
}

fn is_story_mode(mode: &str) -> bool {
    mode.eq_ignore_ascii_case("trainer")
}

fn trainer_mode(ctx: PluginContext) -> bool {
    read_catalog(ctx)
        .map(|catalog| catalog.api_version >= 5 && is_story_mode(&catalog.mode))
        .unwrap_or(false)
}

fn valid_key(key: &str) -> bool {
    !key.is_empty()
        && key
            .chars()
            .all(|ch| ch.is_ascii_alphanumeric() || ch == '_' || ch == '-')
}

fn category_for(id: &str) -> &'static str {
    let key = id.to_ascii_lowercase();
    if key.contains("cash") || key.contains("money") || key.contains("bank") {
        "Argent"
    } else if key.contains("vehicle")
        || key.starts_with("veh_")
        || key.contains("car_")
        || key.contains("siren")
        || key.contains("nitro")
    {
        "Véhicules"
    } else if key.contains("wardrobe")
        || key.contains("outfit")
        || key.contains("clothes")
        || key.contains("skin")
        || key.contains("hair")
        || key.contains("appearance")
        || key.contains("undress")
        || key.contains("nude")
    {
        "Apparence"
    } else if key.contains("weather")
        || key.contains("time")
        || key.contains("gravity")
        || key.contains("traffic")
        || key.contains("world")
        || key.contains("ped_")
        || key.contains("npc_")
    {
        "Monde"
    } else if key.contains("weapon")
        || key.contains("ammo")
        || key.contains("combat")
        || key.contains("damage")
        || key.contains("fire")
        || key.contains("explosion")
        || key.contains("aim")
    {
        "Combat"
    } else if key.contains("chaos") || key.contains("random") || key.contains("rainbomizer") {
        "Options bonus"
    } else {
        "Joueur"
    }
}

fn label_for(id: &str) -> String {
    let known = match id {
        "god_mode" => "Mode dieu",
        "never_wanted" => "Jamais recherché",
        "super_jump" => "Super saut",
        "super_run" => "Course rapide",
        "infinite_stamina" => "Endurance illimitée",
        "infinite_ammo" => "Munitions illimitées",
        "no_reload" => "Rechargement désactivé",
        "fireproof" => "Résistance au feu",
        "no_ragdoll" => "Pas de chute",
        "invisible" => "Invisible",
        "heal" => "Soigner le personnage",
        "clean_player" => "Nettoyer le personnage",
        "clear_wanted" => "Effacer l'indice de recherche",
        "repair_vehicle" => "Réparer le véhicule",
        "clean_vehicle" => "Nettoyer le véhicule",
        "flip_vehicle" => "Remettre le véhicule sur ses roues",
        "tp_waypoint" => "Téléportation au point GPS",
        "toggle_siren" => "Basculer la sirène",
        "spawn_last_vehicle" => "Rappeler le dernier véhicule",
        "refill_ammo" => "Recharger les munitions",
        "refill_fuel" => "Faire le plein",
        "restore_original_character" => "Restaurer le personnage d'origine",
        "randomize_player_outfit" => "Tenue aléatoire",
        "change_player_model" => "Changer de personnage",
        _ => "",
    };
    if !known.is_empty() {
        return known.to_owned();
    }
    id.split(['_', '-'])
        .filter(|part| !part.is_empty())
        .map(|part| {
            let mut chars = part.chars();
            match chars.next() {
                Some(first) => first.to_uppercase().collect::<String>() + chars.as_str(),
                None => String::new(),
            }
        })
        .collect::<Vec<_>>()
        .join(" ")
}

fn capability_available(catalog: &Catalog, id: &str, list: &[Capability]) -> Option<Capability> {
    list.iter()
        .find(|item| item.id == id && item.available_in_mode && valid_key(&item.id))
        .cloned()
        .filter(|_| catalog.mode.eq_ignore_ascii_case("trainer"))
}

fn parse_hash(key: &str) -> Option<u64> {
    let value = key
        .trim()
        .strip_prefix("0x")
        .or_else(|| key.strip_prefix("0X"))?;
    u64::from_str_radix(value, 16).ok()
}

fn load_names_database() -> Option<NameDatabase> {
    let mut roots = Vec::new();
    if let Ok(directory) = std::env::current_dir() {
        roots.push(directory);
    }
    if let Ok(exe) = std::env::current_exe() {
        if let Some(directory) = exe.parent() {
            roots.push(directory.to_path_buf());
            if let Some(parent) = directory.parent() {
                roots.push(parent.to_path_buf());
            }
        }
    }

    for root in roots {
        let path: PathBuf = root.join("menyooStuff").join("names.json");
        if let Ok(bytes) = std::fs::read(path) {
            if let Ok(names) = serde_json::from_slice::<NameDatabase>(&bytes) {
                return Some(names);
            }
        }
    }
    None
}

fn action_result(ctx: PluginContext, action: &str, argument: u64) {
    if !trainer_mode(ctx) {
        ctx.notify(
            "Zenix",
            "Mode histoire requis",
            "Les actions Zenix sont désactivées hors du mode histoire.",
        );
        return;
    }
    let status = ctx.invoke_trainer_action_u64(action, argument);
    match status {
        STATUS_APPLIED | STATUS_QUEUED => {
            ctx.notify("Zenix", "Action envoyée", &label_for(action));
        }
        -3 => ctx.notify(
            "Zenix",
            "Mode histoire requis",
            "Menyoo a bloqué cette action hors du mode histoire.",
        ),
        -2 => ctx.notify(
            "Zenix",
            "Action indisponible",
            "Le jeu ne remplit pas le prérequis de cette action.",
        ),
        _ => ctx.notify("Zenix", "Action non prise en charge", action),
    }
}

fn add_feature_menus(root: &menyoo_plugin_sdk::MenuHandle, ctx: PluginContext, catalog: &Catalog) {
    let mut groups: BTreeMap<&'static str, Vec<Capability>> = BTreeMap::new();
    for feature in &catalog.features {
        if feature.kind.eq_ignore_ascii_case("toggle")
            && feature.available_in_mode
            && valid_key(&feature.id)
            && ctx.get_trainer_feature(&feature.id).is_ok()
        {
            groups
                .entry(category_for(&feature.id))
                .or_default()
                .push(feature.clone());
        }
    }

    for (category, mut features) in groups {
        features.sort_by(|a, b| a.id.cmp(&b.id));
        let Some(menu) = root.register_child_submenu(
            &format!("Réglages {category}"),
            "Options disponibles dans le mode histoire; l'état est lu depuis Menyoo.",
        ) else {
            continue;
        };
        for feature in features {
            let Some(current) = ctx.get_trainer_feature(&feature.id).ok() else {
                continue;
            };
            let key = feature.id.clone();
            let title = label_for(&feature.id);
            let description = format!(
                "Mode histoire uniquement. Option du moteur : {}.",
                feature.id
            );
            menu.on_toggle(&title, &description, current > 0.5, move |enabled| {
                if !trainer_mode(ctx) {
                    ctx.notify(
                        "Zenix",
                        "Mode histoire requis",
                        "Cette option reste désactivée hors du mode histoire.",
                    );
                    return;
                }
                if ctx.get_trainer_feature(&key).is_err() {
                    ctx.notify("Zenix", "Option indisponible", &key);
                    return;
                }
                if ctx.set_trainer_feature(&key, enabled) {
                    ctx.notify(
                        "Zenix",
                        if enabled { "Activé" } else { "Désactivé" },
                        &label_for(&key),
                    );
                } else {
                    ctx.notify("Zenix", "Action refusée par Menyoo", &key);
                }
            });
        }
    }
}

fn action_is_no_argument(action: &Capability) -> bool {
    action
        .arg_type
        .as_deref()
        .map(|kind| {
            matches!(
                kind.trim().to_ascii_lowercase().as_str(),
                "none" | "void" | "no_args" | "no-args"
            )
        })
        .unwrap_or(false)
}

fn is_integer_argument_type(action: &Capability) -> bool {
    let kind = action
        .arg_type
        .as_deref()
        .unwrap_or("")
        .to_ascii_lowercase();
    (kind.contains("u64") || kind.contains("u32") || kind == "integer") && !kind.contains("hash")
}
fn is_numeric_amount_type(action: &Capability) -> bool {
    let kind = action
        .arg_type
        .as_deref()
        .unwrap_or("")
        .to_ascii_lowercase();
    (kind.contains("u64") || kind.contains("u32") || kind == "integer" || kind == "amount")
        && !kind.contains("hash")
        && !kind.contains("enum")
}

fn money_operation(id: &str) -> Option<&'static str> {
    let key = id.to_ascii_lowercase();
    if (key.contains("cash") || key.contains("money"))
        && (key.contains("add") || key.contains("give") || key.contains("deposit"))
    {
        Some("add")
    } else if (key.contains("cash") || key.contains("money"))
        && (key.contains("remove") || key.contains("take") || key.contains("withdraw"))
    {
        Some("remove")
    } else if (key.contains("cash") || key.contains("money")) && key.contains("set") {
        Some("set")
    } else {
        None
    }
}

fn add_action_menus(root: &menyoo_plugin_sdk::MenuHandle, ctx: PluginContext, catalog: &Catalog) {
    let mut groups: BTreeMap<&'static str, Vec<Capability>> = BTreeMap::new();
    let mut money_actions = Vec::new();
    let mut wanted_action = None;

    for action in &catalog.actions {
        if !action.available_in_mode || !valid_key(&action.id) {
            continue;
        }
        if action.id == "set_wanted_level" && is_integer_argument_type(action) {
            wanted_action = Some(action.clone());
        } else if money_operation(&action.id).is_some() && is_numeric_amount_type(action) {
            money_actions.push(action.clone());
        } else if action_is_no_argument(action) {
            groups
                .entry(category_for(&action.id))
                .or_default()
                .push(action.clone());
        }
    }

    if let Some(action) = wanted_action {
        if let Some(menu) =
            root.register_child_submenu("Recherche", "Réglages disponibles dans le mode histoire.")
        {
            let min = action.min.unwrap_or(0.0).clamp(0.0, 5.0) as f32;
            let max = action.max.unwrap_or(5.0).clamp(min as f64, 5.0) as f32;
            menu.on_slider(
                "Niveau recherché",
                "Choisis un niveau dans la plage déclarée par Menyoo.",
                min,
                min,
                max,
                1.0,
                move |level| {
                    let value = level.round().clamp(min, max) as u64;
                    action_result(ctx, "set_wanted_level", value);
                },
            );
            if capability_available(catalog, "clear_wanted", &catalog.actions).is_some() {
                menu.on_action(
                    "Effacer immédiatement",
                    "Retire l'indice de recherche.",
                    move || {
                        action_result(ctx, "clear_wanted", 0);
                    },
                );
            }
        }
    }

    if let Some(menu) = root.register_child_submenu(
        "Argent",
        "Actions d'argent uniquement si l'API du trainer les expose.",
    ) {
        if money_actions.is_empty() {
            menu.on_action(
                "Aucune action d'argent publiée",
                "Zenix n'invente pas de commande; aucune action d'argent compatible n'est déclarée par cette version de Menyoo.",
                move || ctx.notify("Zenix", "Argent indisponible", "L'API Menyoo installée ne publie aucune action d'argent compatible."),
            );
        } else {
            let mut buttons_added = 0usize;
            for action in money_actions {
                let Some(operation) = money_operation(&action.id) else {
                    continue;
                };
                let min = action.min.unwrap_or(0.0).max(0.0);
                let max = action.max.unwrap_or(100_000.0).min(1_000_000_000.0);
                for amount in [1_000_u64, 10_000, 100_000] {
                    if (amount as f64) < min || (amount as f64) > max {
                        continue;
                    }
                    let label = match operation {
                        "add" => format!("Ajouter {amount} $"),
                        "remove" => format!("Retirer {amount} $"),
                        _ => format!("Définir à {amount} $"),
                    };
                    let description =
                        format!("Appelle l'action publiée par Menyoo : {}.", action.id);
                    let key = action.id.clone();
                    menu.on_action(&label, &description, move || {
                        action_result(ctx, &key, amount)
                    });
                    buttons_added += 1;
                }
            }
            if buttons_added == 0 {
                menu.on_action(
                    "Aucun montant compatible",
                    "Les limites déclarées par Menyoo ne correspondent pas aux montants prédéfinis.",
                    move || ctx.notify("Zenix", "Montant indisponible", "Aucun montant prédéfini ne respecte les limites de l'action."),
                );
            }
        }
    }

    for (category, mut actions) in groups {
        actions.sort_by(|a, b| a.id.cmp(&b.id));
        let Some(menu) = root.register_child_submenu(
            &format!("Actions {category}"),
            "Actions natives du trainer, vérifiées par le catalogue du mode histoire.",
        ) else {
            continue;
        };
        for action in actions {
            let key = action.id.clone();
            let title = label_for(&action.id);
            let description = format!("Action story mode publiée par Menyoo : {}.", action.id);
            menu.on_action(&title, &description, move || action_result(ctx, &key, 0));
        }
    }
}

fn add_appearance_menu(
    root: &menyoo_plugin_sdk::MenuHandle,
    ctx: PluginContext,
    catalog: &Catalog,
) {
    let names_database = load_names_database();
    let Some(menu) = root.register_child_submenu(
        "Personnages & tenues",
        "Personnages et tenues du catalogue Menyoo local.",
    ) else {
        return;
    };

    let has_model_action = capability_available(catalog, "change_player_model", &catalog.actions)
        .map(|item| {
            item.arg_type
                .unwrap_or_default()
                .to_ascii_lowercase()
                .contains("hash")
        })
        .unwrap_or(false);

    if has_model_action {
        if let Some(names) = names_database.as_ref() {
            let mut characters: Vec<(String, u64)> = names
                .peds
                .iter()
                .filter_map(|(hash, ped)| {
                    if !ped.category.eq_ignore_ascii_case("player") || ped.name.trim().is_empty() {
                        return None;
                    }
                    Some((ped.name.clone(), parse_hash(hash)?))
                })
                .collect();
            characters.sort_by(|a, b| a.0.cmp(&b.0));
            characters.dedup_by_key(|(_, hash)| *hash);
            characters.truncate(MAX_CHARACTERS);
            for (name, hash) in characters {
                menu.on_action(
                    &format!("Personnage : {name}"),
                    "Change le modèle via l'action officielle du trainer.",
                    move || {
                        action_result(ctx, "change_player_model", hash);
                    },
                );
            }

            let random_models: Vec<u64> = names
                .peds
                .iter()
                .filter_map(|(hash, ped)| {
                    (!ped.model.trim().is_empty() && !ped.name.trim().is_empty())
                        .then(|| parse_hash(hash))
                        .flatten()
                })
                .take(10_000)
                .collect();
            if !random_models.is_empty() {
                menu.on_action(
                    "Personnage aléatoire du catalogue",
                    "Choisit un modèle nommé du catalogue local, sans modifier la configuration.",
                    move || {
                        if !trainer_mode(ctx) {
                            ctx.notify(
                                "Zenix",
                                "Mode histoire requis",
                                "Le changement de personnage est désactivé hors du mode histoire.",
                            );
                            return;
                        }
                        let tick = SystemTime::now()
                            .duration_since(UNIX_EPOCH)
                            .map(|d| d.as_nanos() as usize)
                            .unwrap_or(0);
                        let hash = random_models[tick % random_models.len()];
                        action_result(ctx, "change_player_model", hash);
                    },
                );
            }
        } else {
            menu.on_action(
                "Catalogue de personnages introuvable",
                "Le fichier menyooStuff/names.json est nécessaire au changement de modèle Zenix.",
                move || {
                    ctx.notify(
                        "Zenix",
                        "Catalogue absent",
                        "Vérifie le fichier menyooStuff/names.json de Menyoo.",
                    )
                },
            );
        }

        if capability_available(catalog, "restore_original_character", &catalog.actions).is_some() {
            menu.on_action(
                "Restaurer le personnage d'origine",
                "Restaure le modèle original via Menyoo.",
                move || {
                    action_result(ctx, "restore_original_character", 0);
                },
            );
        }
    } else {
        menu.on_action(
            "Changer de personnage indisponible",
            "Cette version de Menyoo ne publie pas change_player_model dans son API plugin.",
            move || {
                ctx.notify(
                    "Zenix",
                    "Fonction indisponible",
                    "Aucune action de changement de modèle publiée par Menyoo.",
                )
            },
        );
    }

    if ctx.has_v3() {
        menu.on_action(
            "Tenue aléatoire",
            "Utilise la fonction d'apparence exposée par le SDK Menyoo.",
            move || {
                if trainer_mode(ctx) && ctx.randomize_player_outfit() {
                    ctx.notify(
                        "Zenix",
                        "Tenue modifiée",
                        "La fonction de tenue aléatoire a été exécutée.",
                    );
                } else {
                    ctx.notify(
                        "Zenix",
                        "Tenue indisponible",
                        "Menyoo n'a pas accepté l'action.",
                    );
                }
            },
        );
    }

    if let Some(db) = names_database {
        let mut vehicles: Vec<(String, u64)> = db
            .vehicles
            .iter()
            .filter_map(|(hash, name)| {
                let label = name.trim();
                (!label.is_empty())
                    .then(|| Some((label.to_owned(), parse_hash(hash)?)))
                    .flatten()
            })
            .collect();
        vehicles.sort_by(|a, b| a.0.cmp(&b.0));
        vehicles.dedup_by_key(|(_, hash)| *hash);
        vehicles.truncate(MAX_VEHICLES);
        if !vehicles.is_empty() && ctx.has_v2() {
            if let Some(vehicle_menu) = root.register_child_submenu(
                "Véhicules (48)",
                "Sélection de véhicules nommés du catalogue local.",
            ) {
                for (name, hash) in vehicles {
                    vehicle_menu.on_action(
                        &format!("Faire apparaître : {name}"),
                        "Fait apparaître le véhicule via l'API Menyoo.",
                        move || {
                            if trainer_mode(ctx) && ctx.spawn_vehicle(hash, true) {
                                ctx.notify("Zenix", "Véhicule demandé", &name);
                            } else {
                                ctx.notify(
                                    "Zenix",
                                    "Véhicule indisponible",
                                    "Menyoo n'a pas accepté cette demande.",
                                );
                            }
                        },
                    );
                }
            }
        }

        let mut weapons: Vec<(String, u32)> = db
            .weapons
            .iter()
            .filter_map(|(hash, name)| {
                let label = name.trim();
                let parsed = parse_hash(hash)?;
                (parsed <= u32::MAX as u64 && !label.is_empty())
                    .then(|| (label.to_owned(), parsed as u32))
            })
            .collect();
        weapons.sort_by(|a, b| a.0.cmp(&b.0));
        weapons.dedup_by_key(|(_, hash)| *hash);
        weapons.truncate(MAX_WEAPONS);
        if !weapons.is_empty() && ctx.has_v2() {
            if let Some(weapon_menu) = root.register_child_submenu(
                "Armes (32)",
                "Sélection d'armes nommées du catalogue local.",
            ) {
                for (name, hash) in weapons {
                    weapon_menu.on_action(
                        &format!("Ajouter : {name}"),
                        "Demande l'objet au moteur via l'API Menyoo.",
                        move || {
                            if trainer_mode(ctx) && ctx.give_item(hash, 1) {
                                ctx.notify("Zenix", "Objet demandé", &name);
                            } else {
                                ctx.notify(
                                    "Zenix",
                                    "Objet indisponible",
                                    "Menyoo n'a pas accepté cette demande.",
                                );
                            }
                        },
                    );
                }
            }
        }
    }
}

fn on_init(ctx: PluginContext) -> Result<(), String> {
    let root = ctx
        .register_submenu("Zenix", "Menu personnel, mode histoire uniquement.")
        .ok_or_else(|| "Impossible d'enregistrer le menu Zenix".to_owned())?;

    let Some(catalog) = read_catalog(ctx) else {
        root.on_action(
            "API Menyoo v5 requise",
            "Zenix n'active aucune commande sans le catalogue de compatibilité du trainer.",
            move || {
                ctx.notify(
                    "Zenix",
                    "API non compatible",
                    "Menyoo doit exposer le SDK plugin v5.",
                )
            },
        );
        return Ok(());
    };

    if catalog.api_version < 5 || !is_story_mode(&catalog.mode) {
        let mode = catalog.mode.clone();
        root.on_action(
            "Fonctions histoire désactivées",
            "Zenix est volontairement limité à l'installation Menyoo Trainer.",
            move || {
                ctx.notify(
                    "Zenix",
                    "Mode histoire uniquement",
                    &format!(
                        "Mode détecté par Menyoo : {mode}. Aucune commande n'est enregistrée."
                    ),
                )
            },
        );
        ctx.log_info(
            "Zenix a refusé de créer les fonctions : le catalogue n'indique pas le mode trainer.",
        );
        return Ok(());
    }

    let feature_count = catalog
        .features
        .iter()
        .filter(|f| f.available_in_mode && f.kind.eq_ignore_ascii_case("toggle"))
        .count();
    let action_count = catalog
        .actions
        .iter()
        .filter(|a| a.available_in_mode)
        .count();
    let status = format!(
        "Mode histoire actif. {} options et {} actions publiées par Menyoo.",
        feature_count, action_count
    );
    root.on_action(
        "Compatibilité Zenix",
        "Vérifie le mode et les fonctions publiées par Menyoo.",
        move || {
            ctx.notify("Zenix", "Mode histoire", &status);
        },
    );

    add_feature_menus(&root, ctx, &catalog);
    add_action_menus(&root, ctx, &catalog);
    add_appearance_menu(&root, ctx, &catalog);
    ctx.log_info("Zenix initialisé en mode trainer uniquement.");
    Ok(())
}

define_menyoo_plugin! {
    name: "Zenix",
    version: "1.0.0",
    author: "Nebula",
    description: "Menu personnel mode histoire via l'API Menyoo DX12",
    init: on_init,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_trainer_mode_is_enabled() {
        assert!(is_story_mode("trainer"));
        assert!(is_story_mode("TRAINER"));
        assert!(!is_story_mode("online"));
        assert!(!is_story_mode("both"));
    }

    #[test]
    fn feature_groups_are_stable() {
        assert_eq!(category_for("god_mode"), "Joueur");
        assert_eq!(category_for("vehicle_no_damage"), "Véhicules");
        assert_eq!(category_for("randomize_outfit"), "Apparence");
        assert_eq!(category_for("world_gravity"), "Monde");
        assert_eq!(category_for("add_cash"), "Argent");
    }

    #[test]
    fn money_actions_require_amount_semantics() {
        let amount = Capability {
            id: "add_cash".to_owned(),
            arg_type: Some("u64_amount".to_owned()),
            ..Capability::default()
        };
        let hash = Capability {
            id: "add_cash".to_owned(),
            arg_type: Some("u64_hash".to_owned()),
            ..Capability::default()
        };
        assert_eq!(money_operation("add_cash"), Some("add"));
        assert!(is_numeric_amount_type(&amount));
        assert!(!action_is_no_argument(&Capability::default()));
        assert!(!is_numeric_amount_type(&hash));
    }

    #[test]
    fn hashes_are_parsed_as_full_width_values() {
        assert_eq!(parse_hash("0xfbf1dae41545b75d"), Some(0xfbf1dae41545b75d));
        assert_eq!(parse_hash("not-a-hash"), None);
    }
}
