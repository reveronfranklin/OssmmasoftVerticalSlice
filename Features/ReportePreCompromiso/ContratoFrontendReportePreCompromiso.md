# R29 Reporte de precompromiso en el Motor de Formularios

Estado: instalado y publicado en QA el 29/11/2026; validación técnica correcta y aceptación funcional pendiente. POAM omitido provisionalmente por autorización del usuario. No sustituye el reporte de la ficha de solicitudes.

## Fuente y decisiones

Fuente: `ADM_PRE_COMPROMISOS.rdf`, tabla `ADM.ADM_SOL_COMPROMISO`. El usuario confirmó migrar el RDF al Motor y conservar sus fórmulas, incluida la multiplicación de IVA extendido por cantidad que contiene `CF_TOTAL_RENGLON`. La ficha actual consulta `ADM_SOLICITUDES`, un conjunto diferente; su impresión y sus endpoints permanecen sin cambios.

## Acceso

- Registro de ejecutor: `REPORTE_PRECOMP_PDF`.
- Formulario: `REP_PRECOMP`.
- Ruta: `/apps/mfo/reporte/REP_PRECOMP`.
- Aparece en el listado de formularios/reportes después de ejecutar la semilla y conceder permisos.
- Se reutiliza el frontend y el visor existentes del Motor. No requiere nueva página ni descarga forzada ni `window.open`.

No se expone un controlador alternativo de R29 que permita eludir los permisos del Motor. El handler de datos y el generador PDF se invocan desde la lista blanca `MfoRegistroReportes`.

## Parámetros

| Clave de campo | Parámetro resuelto | Tipo | Obligatorio | Comportamiento |
| --- | --- | --- | --- | --- |
| PRESUPUESTO | CodigoPresupuesto | NUMERO/catálogo PRE_PRESUPUESTO | Sí | Entero positivo |
| NUMERO | NumeroSolicitud | TEXTO | No | Número de ADM_SOL_COMPROMISO; vacío consulta el presupuesto completo dentro de los límites |
| FIRMA | Firma | NUMERO | Sí, defecto 0 | Solo 0 o 1, incluso en petición directa al motor |
| No editable | CodigoEmpresa | SISTEMA | Sí | Configuración de empresa del servidor |
| No editable | Usuario | SISTEMA | Sí | Usuario resuelto por el Motor para el pie de impresión |

La empresa del handler siempre proviene de `settings:EmpresaConfig`, no de un campo del usuario. Tipo de solicitud 791 aplica firma 1 por cada documento, sin contaminar las demás solicitudes del lote. La firma 0 corresponde al bloque de Administración y la 1 al de Recursos Humanos; su disposición exacta queda pendiente de comparación visual con Oracle Reports.

## API utilizada

Se conserva el contrato existente del Motor:

1. Obtener la definición del formulario por alias y sus reportes mediante los servicios existentes de `MfoFormulario`/`MfoVersion`/`MfoReporte`.
2. Tomar `reporteId` de esa definición, nunca fijarlo en el frontend.
3. Ejecutar `POST /api/MfoReporte/ejecutar` con JSON:

```json
{
  "reporteId": 123,
  "valores": [
    { "clave": "PRESUPUESTO", "fila": 0, "orden": 0, "valor": "26" },
    { "clave": "NUMERO", "fila": 0, "orden": 0, "valor": "SOL-000123" },
    { "clave": "FIRMA", "fila": 0, "orden": 0, "valor": "0" }
  ]
}
```

Los identificadores son ejemplos, no registros comprobados. Para todas las solicitudes omitir NUMERO o enviar su valor vacío conforme al normalizador del motor. No enviar CodigoEmpresa ni Usuario como campos de negocio.

El Motor comprueba autenticación/identidad, permiso EXPORTAR del formulario y permiso del reporte antes de invocar el delegado. La semilla no concede permisos globales. El administrador debe asignar VER/EXPORTAR y el reporte concreto mediante la administración existente.

## Respuesta y errores

Éxito: HTTP 200, `Content-Type: application/pdf`, `Content-Disposition: inline; filename="Precompromisos.pdf"`, `X-Mfo-Resultado: OK`, `X-Mfo-Filas` igual a cantidad de solicitudes/documentos. Un documento puede contener varias páginas. No hay paginación de negocio ni parámetros page/pageSize. La bitácora MFO conserva el resultado; no se crean respuestas de negocio porque `REGISTRA_EJEC='N'`.

Error o sin datos: JSON del Motor, HTTP 200 con `isValid=false`, `data: []` y mensaje en español. La validación puede agregar errores de campo. Ejemplo resumido:

```json
{ "data": [], "isValid": false, "message": "No hay precompromisos con esos parametros." }
```

Revisar Content-Type antes de crear un Blob. Los errores JSON deben mostrarse dentro del flujo existente. Un cuerpo JSON incompatible puede producir HTTP 400 y un rechazo de permisos sigue el contrato del Motor.

Se rechaza el lote completo si supera 100 solicitudes o 5000 filas hijas en conjunto; no se entregan totales de un subconjunto como si fuera el reporte completo. El límite de filas también se acota al máximo técnico de 20000 y puede reducirse mediante MAX_FILAS. El timeout Oracle es 120 segundos por defecto; el Motor añade su límite de ejecución y el token de cancelación.

## Reglas literales del RDF

- Cantidad presentada: `NVL(cantidad,1)`.
- Precio presentado: `NVL(precio_unitario,monto_imputacion)`.
- IVA: `NVL(precio_unitario * (por_impuesto/100) * cantidad,0)` usando los campos originales, antes del NVL de presentación.
- CF_TOTAL: precio presentado + IVA.
- CF_TOTAL_RENGLON: CF_TOTAL × cantidad presentada.
- CF_TOTAL_IVA: IVA si IVA=1; cero en otro caso, conservado como propiedad del modelo.

Ejemplo deliberado: precio 100, cantidad 3 y alícuota 16 produce IVA 48 y total de renglón 444 según el RDF. No se cambia a 348. No se redondean etapas intermedias; presentación monetaria a dos decimales en es-VE.

Renglones e imputaciones se leen en cursores separados bajo una transacción serializable sin DML de negocio. No se concatenan filtros SQL del usuario. POAM se omite provisionalmente: su cursor está vacío y POAM_PENDIENTE en cabecera indica si existen asociaciones. En esas solicitudes el PDF incluye una nota visible y X-Mfo-Mensaje informa la omisión. Las imputaciones y los importes no se alteran. El usuario creador y la cédula provienen de la solicitud; el usuario que imprime proviene del Motor.

## Dependencias e instalación

`ADM.SP_REP_PRECOMP_GET` necesita las tablas de solicitudes, renglones, imputaciones y sus funciones descriptivas. PRE_METAS no se requiere en esta entrega provisional: su omisión fue autorizada por el usuario al confirmar que está aclarando la fuente. No se inventan denominaciones. Para recuperar POAM habrá que restaurar o identificar la fuente y actualizar el procedimiento y su validación.

Ver README.md para instalación, pruebas y limitaciones de la comparación visual.
