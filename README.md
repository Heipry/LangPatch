# Lang Patch

Extensión de script (PowerShell) para [Playnite](https://playnite.link) que añade la característica **`lang patch`** a los juegos cuyo español requiere un parche o una descarga adicional (traducciones de aficionados, archivos de idioma de la versión física, etc.).

Los datos salen del plugin [Check Localizations](https://github.com/Lacro59/playnite-checklocalizations-plugin), que a su vez los obtiene de PCGamingWiki y Steam. Esta extensión **no está afiliada** a Playnite, a Check Localizations ni a PCGamingWiki.

## Qué problema resuelve

Check Localizations muestra una bandera de España aunque el idioma solo exista como traducción no oficial. Esta extensión separa los juegos con español oficial de los que requieren intervención del usuario, y marca estos últimos con una característica de Playnite, sin llenar la biblioteca de etiquetas.

## Cómo decide

Lee en **solo lectura** los JSON de Check Localizations (una fila por idioma, con estados de interfaz, audio y subtítulos) y revisa únicamente las filas de español:

| Regla | Condición |
|-------|-----------|
| **A** | Alguna fila de español tiene estado *Hackable* (UI, audio o subtítulos) y no existe otra fila de español totalmente oficial (UI y subtítulos nativos, sin nota). |
| **B1** | Una nota de español menciona `retail` y además `download`, `language files` o `converted` (español solo en la versión física más una descarga). |

El resto no se toca. Un juego con español nativo y una nota meramente informativa (regiones, parámetros de idioma, etc.) no recibe la característica. La ausencia de datos o de bandera tampoco implica nada.

## Requisitos

- Windows y Playnite de escritorio.
- Plugin Check Localizations instalado y con datos ya descargados.
- La integración de etiquetas de Check Localizations **no** hace falta.
- Probado con: Playnite `10.67` y Check Localizations `3.3`.

## Instalación

1. Cierra Playnite.
2. Crea la carpeta `%AppData%\Playnite\Extensions\LangPatch`.
3. Copia dentro `extension.yaml` y `LangPatch.psm1`.
4. Abre Playnite. Aparecerá una sección **Lang Patch** en el menú principal (normalmente bajo Extensiones).

## Uso

1. **Lang Patch: simulacion** no cambia nada. Muestra recuentos y guarda un CSV con los juegos que recibirían la característica.
2. Revisa el CSV.
3. **Lang Patch: aplicar caracteristica** muestra la lista, pide confirmación y añade `lang patch` como etiqueta de característica a los juegos que cumplen las reglas.

Se puede repetir tras cada actualización de Check Localizations.

## Seguridad

- No modifica la base de datos directamente: usa solo la API oficial de Playnite (`Database.Features`, `Game.FeatureIds`, `Database.Games.Update`).
- Solo **añade** la característica: nunca quita ni altera otras, y nunca elimina `lang patch` de ningún juego.
- Es idempotente: si el juego ya la tiene, se salta. Una segunda ejecución da 0 cambios.
- Antes de aplicar hay una confirmación explícita.
- Cada cambio se registra en `%AppData%\Playnite\ExtensionsData\LangPatch\changes.csv`, con las características que tenía el juego antes.
- Si quieres una copia extra, cierra Playnite y copia la carpeta `library` antes de aplicar.

## Limitaciones

- Depende del formato **interno** de los archivos de Check Localizations (no es una API pública). Si el plugin cambia ese formato, la extensión puede dejar de encontrar coincidencias sin dar error. Si de repente la simulación da 0 juegos, sospecha de esto.
- La regla B1 se basa en el texto de las notas de PCGamingWiki, que sus editores pueden reescribir.
- Las notas solo existen para datos procedentes de PCGamingWiki. Los idiomas tomados de Steam no traen notas, así que esos casos quedan sin clasificar.
- Un juego que reciba después una traducción oficial conservará la característica: hay que quitarla a mano.
- No distingue qué edición del juego posees (por ejemplo, física frente a digital).

## Créditos y licencia

- [Playnite](https://github.com/JosefNemec/Playnite), de Josef Němec.
- [Check Localizations](https://github.com/Lacro59/playnite-checklocalizations-plugin), de Lacro59 (licencia MIT).
- Datos de idiomas de [PCGamingWiki](https://www.pcgamingwiki.com).

