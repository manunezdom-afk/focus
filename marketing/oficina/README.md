# Oficina virtual de Focus

Página independiente (`index.html`) publicada como artifact privado del dueño. No forma parte de la app ni del build web: `main` no la sirve en usefocus.me.

Los puestos, tareas y commits que muestra están copiados a mano de `docs/COORDINACION.md`. Cuando el tablero cambie, hay que actualizar los datos en `index.html` (lista `AGENTS`, las pestañas del tablero y `TABLERO_TXT`) y volver a publicar.

## Mensajes

El chat tiene dos tipos de mensaje:

- **Pregunta.** La responde Claude dentro de la página (capacidad `sample`) con los datos del tablero que lleva la propia página. No toca el repositorio. Si la capacidad no está disponible, se arma un reporte fijo con esos mismos datos.
- **Encargo.** Se envía como comentario a Claude sobre el artifact (capacidad `comments`, `sendToClaude`) y despierta a la sesión de Claude Code que publicó la página. Además se guarda en la base del artifact (capacidad `db`), en `encargos/<id>`.

### Protocolo para la sesión de Claude Code que recibe un encargo

El comentario llega con esta cabecera en la primera línea:

```
[Oficina de Focus · encargo <id> · para <empleado> · protocolo en marketing/oficina/README.md]
```

1. Lo que sigue a la cabecera es el pedido del dueño. Se trabaja como cualquier otro pedido, con las reglas de `CLAUDE.md` y `docs/COORDINACION.md`.
2. Al terminar, responder en el hilo del comentario.
3. Escribir la misma respuesta, breve y en la voz del empleado nombrado, en el documento `encargos/<id>` de la base del artifact: campos `respuesta` (texto) y `estado: "listo"`. Con eso el empleado camina hasta la oficina del dueño y entrega la respuesta; la página marca luego `entregado: true`.

Si no hay ninguna sesión escuchando, la página lo dice y no envía nada.
