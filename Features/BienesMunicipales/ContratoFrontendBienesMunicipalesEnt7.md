# Contrato frontend Bienes Municipales - Entregable 7

## Base

Procesos masivos usa `DefaultConnectionBM`.

El proceso implementado es cambio masivo de direccion. No edita fisicamente el bien: genera movimientos tipo `T` en `BM_MOV_BIENES`.

## Previsualizar

### `POST /api/BmProcesosMasivos/Preview`

Request:

```json
{
  "codigoIcp": 0,
  "codigoDirOrigen": 0,
  "codigoArticulo": 0,
  "placasCsv": "BM-000001,BM-000002",
  "responsableText": "",
  "codigoDirDestino": 12,
  "conceptoMovId": 50,
  "fechaMovimiento": "2026-06-26",
  "usuarioId": 1,
  "observacion": "Traslado masivo"
}
```

Los filtros de origen son opcionales y se aplican sobre los bienes vigentes de `BM.BM_V_BM1`.
`codigoDirDestino` se usa para mostrar la unidad destino si existe.

### Selectores de origen

`GET /api/Bm1/GetListICP` devuelve ICP/unidades con bienes existentes en `BM.BM_V_BM1`.

`POST /api/Bm1/GetUbicacionesOrigen` devuelve ubicaciones origen con bienes existentes en `BM.BM_V_BM1`.

Request:

```json
{
  "codigoIcp": 0,
  "codigoArticulo": 0,
  "responsableText": "",
  "searchText": "auditoria",
  "page": 1,
  "pageSize": 25
}
```

Response `data[]` usa el mismo formato de `BmUbicacionResponse`. Los campos de direccion no disponibles en `BM.BM_V_BM1` se devuelven en blanco o cero.

Las placas del selector usan `POST /api/Bm1/GetProductMobil` y tambien se filtran desde `BM.BM_V_BM1`.

Response `data[]`:

```json
{
  "codigoProcesoMasivo": 0,
  "codigoProcesoMasivoDet": 0,
  "codigoBien": 10,
  "numeroPlaca": "BM-000001",
  "articulo": "COMPUTADOR",
  "codigoDirOrigen": 20,
  "codigoIcpOrigen": 1001,
  "unidadOrigen": "DIRECCION A",
  "codigoDirDestino": 12,
  "unidadDestino": "DIRECCION B",
  "estado": "PREVIEW",
  "mensaje": "Bien seleccionado para cambio masivo.",
  "codigoMovBien": 0,
  "totalProcesados": 2,
  "totalExitosos": 0,
  "totalRechazados": 0
}
```

## Ejecutar

### `POST /api/BmProcesosMasivos/Execute`

Usa el mismo request de previsualizacion.

Validaciones:

- `codigoDirDestino`, `conceptoMovId` y `fechaMovimiento` son obligatorios.
- La ubicacion destino debe existir en `BM_DIR_BIEN`.
- Bienes con ultimo movimiento `D` o `E` son rechazados.
- Bienes ya ubicados en destino son rechazados.

Resultado:

- Crea cabecera en `BM_PROC_MASIVO`.
- Crea detalle en `BM_PROC_MAS_DET`.
- Inserta movimiento `T` para cada bien exitoso.
- Retorna detalle con totales del lote.

El manejo es parcial: los exitosos quedan aplicados y los rechazados se reportan con mensaje.

## Correccion REQ 09 (2026-11-25)

Instalar `Sql/21_FIX_BM_ING_MOV_MAS.sql` como BM y desplegar backend y frontend
actualizados en conjunto. El script no instala objetos BMC ni modifica conteos.

`POST /api/BmProcesosMasivos/Preview` mantiene su contrato. Cada fila elegible
incluye `codigoBien` y `codigoMovBien` vigente; conservar ambos para ejecutar.
No hay paginacion: `data` contiene el lote completo y `cantidadRegistros` su total.

`POST /api/BmProcesosMasivos/Execute` agrega `bienesCsv`, obligatorio, con pares
`codigoBien:codigoMovBien` separados por coma (hasta 30000 caracteres). Ejemplo:

```json
{
  "codigoIcp": 1001,
  "codigoDirOrigen": 7,
  "codigoArticulo": 0,
  "placasCsv": "",
  "responsableText": "",
  "codigoDirDestino": 8,
  "conceptoMovId": 12,
  "fechaMovimiento": "2026-11-25",
  "usuarioId": 1,
  "observacion": "Traslado autorizado",
  "bienesCsv": "10:99,11:100"
}
```

La ejecucion usa exclusivamente esos bienes de la empresa configurada, sin
ampliar la seleccion por filtros. Si cambia cualquier parametro en pantalla,
se exige otra previsualizacion. Si cambia el movimiento vigente de un bien,
se rechaza esa fila. Filas rechazadas en preview conservan movimiento 0 y
no se trasladan. Una ejecucion terminada exige una nueva previsualizacion
antes de volver a ejecutar.

Se mantiene `ResultDto<List<BmProcesoMasivoResponse>>`: `isValid`, `message`,
`data`, `page`, `totalPage`, `cantidadRegistros`. Cada fila conserva `estado`,
`mensaje`, `codigoMovBien`, `totalProcesados`, `totalExitosos` y `totalRechazados`.
Por ejemplo, una fila fallida contiene `estado: "RECHAZADO"`, `codigoMovBien: 0`
y el motivo en `mensaje`. `isValid: true` indica que el proceso termino, no que
todas sus filas fueron exitosas; revisar siempre los totales y estados.

Los errores por bien revierten solo ese movimiento y guardan detalle rechazado.
Errores globales de parametros, destino, concepto o persistencia de auditoria
revierten el proceso completo y retornan `isValid: false`. El concepto debe
pertenecer al titulo 4 y a la empresa configurada. `usuarioId` debe ser positivo;
el frontend lo obtiene de la sesion y no permite editarlo manualmente.

Las escrituras de estos flujos se serializan mediante bloqueos exclusivos de
BM_BIENES, BM_MOV_BIENES y BM_SOL_MOV_BIENES en ese orden. Esto protege los
identificadores legacy MAX+1 sin reiniciar secuencias; puede hacer esperar otras
escrituras mientras dura un lote. Validar tiempos con volumen real.

### Cursor de previsualizacion verificado en QA

Aplicar tambien `Sql/22_FIX_BM_MOV_LECTURAS.sql`: actualiza el cursor de
`SP_BM_PROC_MAS_PRE` para incluir `NRO_PLACA` y los campos de respuesta esperados
por el backend. La ruta y el cuerpo de Preview no cambian.
Prueba controlada aprobada: 3 bienes procesados, 1 exitoso y 2 rechazados
(uno por version desactualizada y otro por fallo inducido de auditoria).
Al volver a previsualizar sin el fallo inducido, los 3 bienes se trasladaron
correctamente. Se comprobo que no hubo movimientos duplicados al repetir
el snapshot anterior ni movimiento persistido de la fila que fallo.
