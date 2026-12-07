# Contrato Frontend - ReporteTimbreFiscal

El nombre y el RIF del agente se toman de la orden de pago. Si alguno no fue
guardado en la orden, el backend lo completa con la empresa definida en
`settings:EmpresaConfig`; el frontend no debe enviar el codigo de empresa.

## Objetivo

Migrar el reporte `tax-stamp-voucher` del ReportServer al backend vertical slice y mostrar el PDF en preview desde `/apps/adm/ordenPago/`.

## Endpoints

### Obtener datos

- Metodo: `POST`
- Ruta: `/api/ReporteTimbreFiscal/GetByCodigo`
- Body:

```json
{
  "codigoOrdenPago": 149
}
```

### Generar PDF

- Metodo: `POST`
- Ruta: `/api/ReporteTimbreFiscal/pdf`
- Body:

```json
{
  "codigoOrdenPago": 149,
  "usuario": "jperez"
}
```

La respuesta es `application/pdf` con `Content-Disposition: inline`.

`usuario` corresponde al usuario conectado. El visor lo obtiene mediante
`useAuth()` y el interceptor de `ossmmasofApiVertical` garantiza su inclusion
desde `localStorage.userData` para este endpoint. Si llega vacio o nulo, el
backend responde HTTP `400` y no genera el PDF. El usuario y la fecha/hora de
impresion se presentan en el lado izquierdo del footer de todas las paginas.

El PDF incluye ademas, sobre la fila de auditoria y en todas las paginas, las
lineas de firma `BENEFICIARIO` y `DIRECTOR(A) DE ADMINISTRACION`, iguales a las
del Comprobante de Retencion IVA y del Comprobante de Retencion ISLR. Son
espacios para firma manuscrita: no se cargan nombres ni cedulas desde la base y
no requieren ningun campo adicional en el request.

Cuando la orden de pago asociada tiene `status = "AN"` (requerimiento 300), el
PDF imprime la leyenda `ORDEN ANULADA` centrada en rojo negrita (16 pt) debajo
del bloque de totales (unificada con Orden de Pago, IVA e ISLR, reemplazando
la leyenda previa `REPORTE ANULADO`). No cambian la ruta, el request ni la
integracion del visor.

## Respuesta de datos

```json
{
  "data": {
    "header": {
      "codigoOrdenPago": 149,
      "numeroOrdenPago": "OP-000149",
      "nombreAgenteRetencion": "CONCEJO MUNICIPAL DEL MUNICIPIO CHACAO",
      "rifAgenteRetencion": "G200000000",
      "nombreContribuyente": "PROVEEDOR",
      "rifContribuyente": "J000000000",
      "motivo": "Concepto de la orden de pago",
      "status": "AP",
      "baseImponible": 1000.00,
      "montoRetencion": 1.00
    },
    "documentos": [
      {
        "numeroControlFactura": "00-00000001",
        "numeroFactura": "FAC-001",
        "montoDocumento": 1160.00,
        "montoExento": 0.00,
        "montoIva": 160.00
      }
    ]
  },
  "isValid": true,
  "message": "Success"
}
```

## Notas de integracion

- El frontend debe consumir `/ReporteTimbreFiscal/pdf` mediante `ossmmasofApiVertical`.
- La respuesta debe convertirse a `Blob` y mostrarse en `ReportViewAsync`.
- No descargar automaticamente ni abrir en una pestana externa.
- El payload combina la orden seleccionada con el usuario conectado:
  `{ codigoOrdenPago, usuario: user?.username ?? '' }`.
