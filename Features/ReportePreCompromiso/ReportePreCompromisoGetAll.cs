using System.Data;
using System.Globalization;
using Oracle.ManagedDataAccess.Client;
using OssmmasoftVerticalSlice.ContextDB;
using OssmmasoftVerticalSlice.Helpers;

namespace OssmmasoftVerticalSlice.Features.ReportePreCompromiso;

public record ReportePreCompromisoQuery(int CodigoPresupuesto = 0, string? NumeroSolicitud = null, int Firma = 0);
public record PrecompLinea(int CodigoDetalle, int CodigoImputacion, string Material, decimal? CantidadOrigen,
    decimal? PrecioOrigen, decimal? PorImpuesto, decimal MontoImputacion)
{
    public decimal Cantidad => CantidadOrigen ?? 1m;
    public decimal PrecioUnitario => PrecioOrigen ?? MontoImputacion;
    // R29: decision expresa de conservar exactamente las formulas del RDF.
    // IVA usa cantidad/precio originales, no sus NVL de presentacion.
    public decimal Iva => PrecioOrigen.HasValue && PorImpuesto.HasValue && CantidadOrigen.HasValue
        ? PrecioOrigen.Value * (PorImpuesto.Value / 100m) * CantidadOrigen.Value : 0m;
    public decimal PrecioConIva => PrecioUnitario + Iva;
    public decimal Total => PrecioConIva * Cantidad;
    public decimal TotalIvaRdf => Iva == 1m ? Iva : 0m;
}
public record PrecompImputacion(int CodigoImputacion, string Icp, string Puc, string DenominacionIcp,
    string DenominacionPuc, string Financiado, decimal Monto);
public record PrecompPoam(string Icp, string Proyecto, string Meta, decimal Cantidad, bool RamaCompromiso);
public record PrecompDocumento(int CodigoSolicitud, string NumeroSolicitud, DateTime? FechaSolicitud,
    int TipoSolicitud, string Estado, string Solicitante, string Proveedor, string Motivo,
    string Entidad, string UsuarioCreador, string CedulaCreador, int FirmaEfectiva, bool PoamPendiente = false)
{
    public List<PrecompLinea> Lineas { get; init; } = [];
    public List<PrecompImputacion> Imputaciones { get; init; } = [];
    public List<PrecompPoam> Poam { get; init; } = [];
    public decimal TotalGeneral => Lineas.Sum(l => l.Total);
    public decimal TotalGeneralIvaRdf => Lineas.Sum(l => l.TotalIvaRdf);
}

public class ReportePreCompromisoHandler(ConnectionDB conexiones, IConfiguration config)
{
    public async Task<ResultDto<List<PrecompDocumento>>> HandleAsync(ReportePreCompromisoQuery query,
        CancellationToken cancelacion = default, int timeout = 120, int maxFilas = 5000)
    {
        if (query.CodigoPresupuesto <= 0) return Invalid("Indique el presupuesto del reporte.");
        if (query.Firma is not (0 or 1)) return Invalid("Firma debe ser 0 o 1.");
        if (query.NumeroSolicitud?.Length > 100) return Invalid("Numero de solicitud demasiado largo.");
        if (!int.TryParse(config["settings:EmpresaConfig"], out var empresa) || empresa <= 0)
            return Invalid("EmpresaConfig debe ser un numero positivo.");
        using var cn = conexiones.GetAdmConnection();
        try { await cn.OpenAsync(cancelacion); }
        catch (OperationCanceledException) { throw; }
        catch (Exception ex) { return Invalid($"Error de conexion ADM: {ex.Message}"); }
        try
        {
            using var tx = cn.BeginTransaction(IsolationLevel.Serializable);
            using var cmd = new OracleCommand("ADM.SP_REP_PRECOMP_GET", cn)
            { Transaction = tx, CommandType = CommandType.StoredProcedure, BindByName = true, CommandTimeout = Math.Clamp(timeout, 1, 240) };
            cmd.Parameters.Add("p_Empresa", OracleDbType.Int32).Value = empresa;
            cmd.Parameters.Add("p_Presupuesto", OracleDbType.Int32).Value = query.CodigoPresupuesto;
            cmd.Parameters.Add("p_Numero", OracleDbType.Varchar2, 100).Value = ReportePreCompromisoDb.DbNumero(query.NumeroSolicitud);
            foreach (var nombre in new[] { "p_Cabeceras", "p_Lineas", "p_Imputaciones", "p_Poam" })
                cmd.Parameters.Add(nombre, OracleDbType.RefCursor, ParameterDirection.Output);
            using var reader = await cmd.ExecuteReaderAsync(cancelacion);
            var docs = new Dictionary<int, PrecompDocumento>();
            while (await reader.ReadAsync(cancelacion))
            {
                if (docs.Count >= 100) return Invalid("El reporte supera 100 solicitudes. Indique un numero de solicitud.");
                var tipo = ReportePreCompromisoDb.Int(reader, "TIPO_SOL_COMPROMISO_ID");
                var doc = new PrecompDocumento(ReportePreCompromisoDb.Int(reader, "CODIGO_SOL_COMPROMISO"),
                    ReportePreCompromisoDb.Text(reader, "NUMERO_SOLICITUD"), ReportePreCompromisoDb.Fecha(reader, "FECHA_SOLICITUD"),
                    tipo, ReportePreCompromisoDb.Text(reader, "ESTADO"), ReportePreCompromisoDb.Text(reader, "SOLICITANTE"),
                    ReportePreCompromisoDb.Text(reader, "PROVEEDOR"), ReportePreCompromisoDb.Text(reader, "MOTIVO"),
                    ReportePreCompromisoDb.Text(reader, "ENTIDAD"), ReportePreCompromisoDb.Text(reader, "USUARIO_CREADOR"),
                    ReportePreCompromisoDb.Text(reader, "CEDULA_CREADOR"), tipo == 791 ? 1 : query.Firma,
                    ReportePreCompromisoDb.Int(reader, "POAM_PENDIENTE") == 1);
                docs.Add(doc.CodigoSolicitud, doc);
            }
            var filas = 0;
            async Task LeerHijos(Action<PrecompDocumento, IDataRecord> mapear)
            {
                if (!await reader.NextResultAsync(cancelacion)) throw new InvalidDataException("Falta un cursor del reporte.");
                while (await reader.ReadAsync(cancelacion))
                {
                    if (++filas > Math.Clamp(maxFilas, 1, 20000)) throw new InvalidDataException("Se excedio el limite de filas. Refine la solicitud; no se genero un PDF parcial.");
                    var id = ReportePreCompromisoDb.Int(reader, "CODIGO_SOLICITUD");
                    if (!docs.TryGetValue(id, out var doc)) throw new InvalidDataException("Cursor con solicitud ajena al reporte.");
                    mapear(doc, reader);
                }
            }
            await LeerHijos((d,r) => d.Lineas.Add(new(ReportePreCompromisoDb.Int(r,"CODIGO_DETALLE_SOLICITUD"),
                ReportePreCompromisoDb.Int(r,"CODIGO_PUC_SOLICITUD"), ReportePreCompromisoDb.Text(r,"MATERIAL"),
                ReportePreCompromisoDb.Num(r,"CANTIDAD"), ReportePreCompromisoDb.Num(r,"PRECIO_UNITARIO"),
                ReportePreCompromisoDb.Num(r,"POR_IMPUESTO"), ReportePreCompromisoDb.Num(r,"MONTO") ?? 0)));
            await LeerHijos((d,r) => d.Imputaciones.Add(new(ReportePreCompromisoDb.Int(r,"CODIGO_PUC_SOLICITUD"),
                ReportePreCompromisoDb.Text(r,"ICP"), ReportePreCompromisoDb.Text(r,"PUC"),
                ReportePreCompromisoDb.Text(r,"DENOMINACION_ICP"), ReportePreCompromisoDb.Text(r,"DENOMINACION_PUC"),
                ReportePreCompromisoDb.Text(r,"FINANCIADO"), ReportePreCompromisoDb.Num(r,"MONTO") ?? 0)));
            await LeerHijos((d,r) => d.Poam.Add(new(ReportePreCompromisoDb.Text(r,"ICP"),
                ReportePreCompromisoDb.Text(r,"PROYECTO"), ReportePreCompromisoDb.Text(r,"META"),
                ReportePreCompromisoDb.Num(r,"CANTIDAD_META") ?? 0, ReportePreCompromisoDb.Int(r,"RAMA_COMPROMISO")==1)));
            return new(docs.Values.ToList()) { IsValid = true, CantidadRegistros = docs.Count,
                Total1 = docs.Values.Sum(d => d.TotalGeneral), Page = 0, TotalPage = 0 };
        }
        catch (OperationCanceledException) { throw; }
        catch (Exception ex) { return Invalid($"Error tecnico del reporte: {ex.Message}"); }
    }
    private static ResultDto<List<PrecompDocumento>> Invalid(string mensaje) => new(null!) { IsValid=false, Message=mensaje };
}

internal static class ReportePreCompromisoDb
{
    public static object DbNumero(string? value) => string.IsNullOrWhiteSpace(value) ? DBNull.Value : value.Trim();
    public static string Text(IDataRecord r,string n) => r[n] == DBNull.Value ? "" : Convert.ToString(r[n],CultureInfo.InvariantCulture)?.Trim() ?? "";
    public static decimal? Num(IDataRecord r,string n) => r[n] == DBNull.Value ? null : Convert.ToDecimal(r[n],CultureInfo.InvariantCulture);
    public static int Int(IDataRecord r,string n) => (int)(Num(r,n) ?? 0);
    public static DateTime? Fecha(IDataRecord r,string n) => r[n] == DBNull.Value ? null : Convert.ToDateTime(r[n],CultureInfo.InvariantCulture);
}
