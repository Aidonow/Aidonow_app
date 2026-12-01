# Prototypes HTML

Maquettes HTML statiques qui servent de référence pour coder les views Rails.
Ce dossier n'est pas chargé par l'app : rien ici n'est servi en production.

## Convention
Un fichier par écran, nommé comme la view qu'il prépare :

| Prototype | View Rails |
|---|---|
| `events_index.html` | `app/views/events/index.html.erb` |
| `events_show.html` | `app/views/events/show.html.erb` |
| `preferences_edit.html` | `app/views/preferences/edit.html.erb` |

Les images et le CSS propres aux maquettes vont dans `prototypes/assets/`.

## Pour voir un prototype
Ouvre le fichier directement dans le navigateur (double-clic), ou :
`explorer.exe prototypes/events_show.html` (WSL).

## Rappel charte
- Police logo : Bricolage Grotesque
- Corail : `#FF6E5A` · Fond des pages : `#FFF8F2`
