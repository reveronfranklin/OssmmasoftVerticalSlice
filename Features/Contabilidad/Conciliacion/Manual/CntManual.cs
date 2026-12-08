using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Oracle.ManagedDataAccess.Client;
using Oracle.ManagedDataAccess.Types;
using OssmmasoftVerticalSlice.ContextDB;
using OssmmasoftVerticalSlice.Helpers;
using System.Data;
using System.Security.Claims;

namespace OssmmasoftVerticalSlice.Features.Contabilidad;

public record CntManualCatalogQuery(int UsuarioId, int CodigoCuentaBanco = 0, string Buscar = "", int Pagina = 1, int Tamano = 30);
public record CntManualSaldoSugQuery(int UsuarioId, int CodigoCuentaBanco, DateTime? FechaDesde);
public record CntManualCapQuery(int UsuarioId, string Clase, int CodigoMaestro = 0, int CodigoDetalle = 0, int CodigoCuentaBanco = 0, DateTime? FechaDesde = null, DateTime? FechaHasta = null);
public record CntManualTipo(int DescripcionId, string Codigo, string Descripcion, string Columna, string Signo);
public record CntManualDocumento(int CodigoCheque, string NumeroDocumento, string Descripcion, decimal Monto, string Status, string TipoCodigo, string Origen = "CHEQUE");
public record CntManualCatalogResponse(List<CntManualTipo> TiposTransaccion, List<CntManualTipo> TiposDocumento, List<CntManualDocumento> Documentos, int TotalDocumentos);
public record CntManualSaldoSugResponse(decimal? SaldoSugerido, string Origen, string Referencia, DateTime? FechaReferencia);
public record CntManualCapResponse(bool PuedeEditarMaestro, bool PuedeInsertarDetalle, bool PuedeEditarDetalle, string MotivoMaestro, string MotivoDetalle);
public record CntManualSaveResponse(int Codigo, int CodigoMaestro);
public record CntManualEstadoCommand(int UsuarioId, int CodigoEstadoCuenta, int CodigoCuentaBanco, string NumeroEstadoCuenta, DateTime? FechaDesde, DateTime? FechaHasta, decimal? SaldoInicial, decimal? SaldoFinal, string ClaveOperacion = "");
public record CntManualDetalleCommand(int UsuarioId, int CodigoDetalleEdoCta, int CodigoEstadoCuenta, int TipoTransaccionId, string NumeroTransaccion, DateTime? FechaTransaccion, string Descripcion, decimal? Monto, int? CodigoCheque = null, string ClaveOperacion = "");
public record CntManualLibroCommand(int UsuarioId, int CodigoDetalleLibro, int CodigoLibro, int CodigoCuentaBanco, DateTime? FechaLibro, int TipoDocumentoId, string NumeroDocumento, string Descripcion, decimal? Monto, int? CodigoCheque = null, string ClaveOperacion = "");

[ApiController]
[Authorize]
[Route("api/CntConciliacionManual")]
public class CntManualController(CntManualHandler handler) : ControllerBase
{
    [HttpPost("Catalogos")]
    public async Task<IActionResult> Catalogos(CntManualCatalogQuery value) => Ok(await handler.Catalogos(value, User, Request));
    [HttpPost("SaldoInicialSugerido")]
    public async Task<IActionResult> SaldoInicialSugerido(CntManualSaldoSugQuery value) => Ok(await handler.SaldoInicialSugerido(value, User, Request));
    [HttpPost("Capacidades")]
    public async Task<IActionResult> Capacidades(CntManualCapQuery value) => Ok(await handler.Capacidades(value, User, Request));
    [HttpPost("GuardarEstado")]
    public async Task<IActionResult> GuardarEstado(CntManualEstadoCommand value) => Ok(await handler.GuardarEstado(value, User, Request));
    [HttpPost("GuardarDetalle")]
    public async Task<IActionResult> GuardarDetalle(CntManualDetalleCommand value) => Ok(await handler.GuardarDetalle(value, User, Request));
    [HttpPost("GuardarLibro")]
    public async Task<IActionResult> GuardarLibro(CntManualLibroCommand value) => Ok(await handler.GuardarLibro(value, User, Request));
}

public class CntManualHandler(ConnectionDB db, IConfiguration config)
{
    private static ResultDto<T> Invalid<T>(string message) => new(default!) { IsValid = false, Message = message };
    private static void Add(OracleCommand cmd, string name, OracleDbType type, object? value) => cmd.Parameters.Add(name, type).Value = value ?? DBNull.Value;
    private static OracleCommand Command(OracleConnection cn, string method) => new("CNT.PKG_CNT_MANUAL." + method, cn) { BindByName = true, CommandType = CommandType.StoredProcedure };
    private static string Clean(string message) => message.StartsWith("ORA-20063:") ? message.Split('\n')[0].Replace("ORA-20063:", "").Trim() : message;
    private static bool Money(decimal? value) => value.HasValue && value.Value >= -9000000000000m && value.Value <= 9000000000000m && decimal.Round(value.Value, 2) == value.Value;
    private static bool Key(int id, string key) => id > 0 || (!string.IsNullOrWhiteSpace(key) && key.Length <= 64);
    private static bool Text(string? number, string? description) => !string.IsNullOrWhiteSpace(number) && number.Trim().Length <= 20 && !string.IsNullOrWhiteSpace(description) && description.Trim().Length <= 1000;
    private static async Task<string?> Open(OracleConnection cn)
    {
        try { await cn.OpenAsync(); return null; }
        catch (Exception ex) { return $"Error tecnico al abrir conexion CNT: {ex.Message}"; }
    }
    private static async Task<List<T>> Read<T>(OracleParameter parameter, Func<IDataReader, T> map)
    {
        using var cursor = (OracleRefCursor)parameter.Value;
        using var reader = cursor.GetDataReader();
        var rows = new List<T>();
        while (await reader.ReadAsync()) rows.Add(map(reader));
        return rows;
    }
    private static bool HasColumn(IDataReader r, string name)
    {
        for (var i = 0; i < r.FieldCount; i++)
            if (string.Equals(r.GetName(i), name, StringComparison.OrdinalIgnoreCase)) return true;
        return false;
    }
    private static decimal? ReadNullableDecimal(IDataReader r, string name)
    {
        var ord = r.GetOrdinal(name);
        return r.IsDBNull(ord) ? null : Convert.ToDecimal(r.GetValue(ord));
    }
    private static DateTime? ReadNullableDate(IDataReader r, string name)
    {
        var ord = r.GetOrdinal(name);
        return r.IsDBNull(ord) ? null : Convert.ToDateTime(r.GetValue(ord));
    }
    public async Task<ResultDto<CntManualCatalogResponse>> Catalogos(CntManualCatalogQuery value, ClaimsPrincipal user, HttpRequest request)
    {
        var access = await CntCatalogAdminSupport.ValidateAsync(db, config, user, request, value.UsuarioId, CntSecurity.ConciliacionView);
        if (!access.IsValid) return Invalid<CntManualCatalogResponse>(access.Message);
        if (value.CodigoCuentaBanco < 0 || value.Pagina < 1 || value.Tamano < 1 || value.Tamano > 100 || (value.Buscar?.Length ?? 0) > 200)
            return Invalid<CntManualCatalogResponse>("Filtros de catalogo invalidos.");
        using var cn = db.GetCntConnection();
        var error = await Open(cn); if (error is not null) return Invalid<CntManualCatalogResponse>(error);
        try
        {
            using var cmd = Command(cn, "CATALOGOS");
            Add(cmd, "p_EMPRESA", OracleDbType.Int32, access.Empresa); Add(cmd, "p_CUENTA", OracleDbType.Int32, value.CodigoCuentaBanco);
            Add(cmd, "p_BUSCAR", OracleDbType.Varchar2, CntDb.StringDbValue(value.Buscar)); Add(cmd, "p_PAGINA", OracleDbType.Int32, value.Pagina); Add(cmd, "p_TAMANO", OracleDbType.Int32, value.Tamano);
            var tdt = cmd.Parameters.Add("p_TDT", OracleDbType.RefCursor, ParameterDirection.Output);
            var tdd = cmd.Parameters.Add("p_TDD", OracleDbType.RefCursor, ParameterDirection.Output);
            var doc = cmd.Parameters.Add("p_DOC", OracleDbType.RefCursor, ParameterDirection.Output);
            var total = cmd.Parameters.Add("p_TOTAL", OracleDbType.Int32, ParameterDirection.Output);
            var msg = cmd.Parameters.Add("p_Message", OracleDbType.Varchar2, 4000, null, ParameterDirection.Output);
            await cmd.ExecuteNonQueryAsync();
            var text = CntDb.GetMessage(msg); if (!CntDb.IsSuccessMessage(text)) return Invalid<CntManualCatalogResponse>(Clean(text));
            CntManualTipo Tipo(IDataReader r) => new(r.SafeGetInt32("DESCRIPCION_ID"), r.SafeGetString("CODIGO"), r.SafeGetString("DESCRIPCION"), r.SafeGetString("COLUMNA"), r.SafeGetString("SIGNO"));
            var data = new CntManualCatalogResponse(await Read(tdt, Tipo), await Read(tdd, Tipo),
                await Read(doc, r => new CntManualDocumento(
                    r.SafeGetInt32("CODIGO_CHEQUE"),
                    r.SafeGetString("NUMERO_DOCUMENTO"),
                    r.SafeGetString("DESCRIPCION"),
                    r.SafeGetDecimal("MONTO"),
                    r.SafeGetString("STATUS"),
                    r.SafeGetString("TIPO_CODIGO"),
                    HasColumn(r, "ORIGEN") ? r.SafeGetString("ORIGEN") : "CHEQUE")), CntDb.GetIntOutput(total));
            return new(data) { IsValid = true, Message = text, Page = value.Pagina, CantidadRegistros = data.TotalDocumentos, TotalPage = (int)Math.Ceiling((double)data.TotalDocumentos / value.Tamano) };
        }
        catch (Exception ex) { return Invalid<CntManualCatalogResponse>($"Error tecnico: {ex.Message}"); }
    }
    public async Task<ResultDto<CntManualSaldoSugResponse>> SaldoInicialSugerido(CntManualSaldoSugQuery value, ClaimsPrincipal user, HttpRequest request)
    {
        var access = await CntCatalogAdminSupport.ValidateAsync(db, config, user, request, value.UsuarioId, CntSecurity.ConciliacionView);
        if (!access.IsValid) return Invalid<CntManualSaldoSugResponse>(access.Message);
        if (value.CodigoCuentaBanco <= 0 || !value.FechaDesde.HasValue)
            return new(new(null, "NINGUNO", string.Empty, null)) { IsValid = true, Message = "OK" };
        using var cn = db.GetCntConnection(); var error = await Open(cn); if (error is not null) return Invalid<CntManualSaldoSugResponse>(error);
        try
        {
            using var cmd = Command(cn, "SALDO_INICIAL_SUG");
            Add(cmd, "p_EMPRESA", OracleDbType.Int32, access.Empresa);
            Add(cmd, "p_CUENTA", OracleDbType.Int32, value.CodigoCuentaBanco);
            Add(cmd, "p_DESDE", OracleDbType.Date, value.FechaDesde.Value.Date);
            var rows = cmd.Parameters.Add("p_ResultSet", OracleDbType.RefCursor, ParameterDirection.Output);
            var msg = cmd.Parameters.Add("p_Message", OracleDbType.Varchar2, 4000, null, ParameterDirection.Output);
            await cmd.ExecuteNonQueryAsync();
            var text = CntDb.GetMessage(msg); if (!CntDb.IsSuccessMessage(text)) return Invalid<CntManualSaldoSugResponse>(Clean(text));
            var data = await Read(rows, r => new CntManualSaldoSugResponse(
                ReadNullableDecimal(r, "SALDO_SUGERIDO"),
                r.SafeGetString("ORIGEN"),
                r.SafeGetString("REFERENCIA"),
                ReadNullableDate(r, "FECHA_REFERENCIA")));
            return data.Count == 1 ? new(data[0]) { IsValid = true, Message = text } : new(new(null, "NINGUNO", string.Empty, null)) { IsValid = true, Message = text };
        }
        catch (Exception ex) { return Invalid<CntManualSaldoSugResponse>($"Error tecnico: {ex.Message}"); }
    }
    public async Task<ResultDto<CntManualCapResponse>> Capacidades(CntManualCapQuery value, ClaimsPrincipal user, HttpRequest request)
    {
        var access = await CntCatalogAdminSupport.ValidateAsync(db, config, user, request, value.UsuarioId, CntSecurity.ConciliacionView);
        if (!access.IsValid) return Invalid<CntManualCapResponse>(access.Message);
        if (value.Clase is not ("E" or "L") || value.CodigoMaestro < 0 || value.CodigoDetalle < 0) return Invalid<CntManualCapResponse>("Seleccion invalida.");
        using var cn = db.GetCntConnection(); var error = await Open(cn); if (error is not null) return Invalid<CntManualCapResponse>(error);
        try
        {
            using var cmd = Command(cn, "CAPACIDADES");
            Add(cmd, "p_EMPRESA", OracleDbType.Int32, access.Empresa); Add(cmd, "p_CLASE", OracleDbType.Varchar2, value.Clase);
            Add(cmd, "p_ID", OracleDbType.Int32, value.CodigoMaestro); Add(cmd, "p_DETALLE", OracleDbType.Int32, value.CodigoDetalle);
            Add(cmd, "p_CUENTA", OracleDbType.Int32, value.CodigoCuentaBanco); Add(cmd, "p_DESDE", OracleDbType.Date, CntDb.DbValue(value.FechaDesde)); Add(cmd, "p_HASTA", OracleDbType.Date, CntDb.DbValue(value.FechaHasta));
            var rows = cmd.Parameters.Add("p_ResultSet", OracleDbType.RefCursor, ParameterDirection.Output);
            var msg = cmd.Parameters.Add("p_Message", OracleDbType.Varchar2, 4000, null, ParameterDirection.Output);
            await cmd.ExecuteNonQueryAsync(); var text = CntDb.GetMessage(msg); if (!CntDb.IsSuccessMessage(text)) return Invalid<CntManualCapResponse>(Clean(text));
            var data = await Read(rows, r => new CntManualCapResponse(r.SafeGetInt32("PUEDE_EDITAR") == 1, r.SafeGetInt32("PUEDE_INSERTAR") == 1, r.SafeGetInt32("PUEDE_EDITAR_DET") == 1, r.SafeGetString("MOTIVO_MAESTRO"), r.SafeGetString("MOTIVO_DETALLE")));
            return data.Count == 1 ? new(data[0]) { IsValid = true, Message = text } : Invalid<CntManualCapResponse>("No se pudieron determinar las capacidades.");
        }
        catch (Exception ex) { return Invalid<CntManualCapResponse>($"Error tecnico: {ex.Message}"); }
    }
    private async Task<ResultDto<CntManualSaveResponse>> Save(int userId, ClaimsPrincipal user, HttpRequest request, string method, int id, int parent, Action<OracleCommand> bind)
    {
        var access = await CntCatalogAdminSupport.ValidateAsync(db, config, user, request, userId, CntSecurity.ConciliacionAdmin);
        if (!access.IsValid) return Invalid<CntManualSaveResponse>(access.Message);
        using var cn = db.GetCntConnection(); var error = await Open(cn); if (error is not null) return Invalid<CntManualSaveResponse>(error);
        try
        {
            using var tx = cn.BeginTransaction();
            using var cmd = Command(cn, method); cmd.Transaction = tx;
            Add(cmd, "p_EMPRESA", OracleDbType.Int32, access.Empresa); Add(cmd, "p_USUARIO", OracleDbType.Int32, userId);
            var idParam = cmd.Parameters.Add("p_ID", OracleDbType.Int32, ParameterDirection.InputOutput); idParam.Value = id;
            OracleParameter? parentParam = null;
            if (method == "LIBRO_SAVE") { parentParam = cmd.Parameters.Add("p_LIBRO", OracleDbType.Int32, ParameterDirection.InputOutput); parentParam.Value = parent; }
            bind(cmd);
            var msg = cmd.Parameters.Add("p_Message", OracleDbType.Varchar2, 4000, null, ParameterDirection.Output);
            await cmd.ExecuteNonQueryAsync(); var text = CntDb.GetMessage(msg);
            if (!CntDb.IsSuccessMessage(text)) { tx.Rollback(); return Invalid<CntManualSaveResponse>(Clean(text)); }
            var codigo = CntDb.GetIntOutput(idParam);
            var codigoMaestro = parentParam is not null ? CntDb.GetIntOutput(parentParam) : method == "ESTADO_SAVE" ? codigo : parent;
            tx.Commit();
            return new(new(codigo, codigoMaestro)) { IsValid = true, Message = "Guardado correctamente." };
        }
        catch (Exception ex) { return Invalid<CntManualSaveResponse>($"Error tecnico: {ex.Message}"); }
    }
    public Task<ResultDto<CntManualSaveResponse>> GuardarEstado(CntManualEstadoCommand v, ClaimsPrincipal user, HttpRequest request)
    {
        if (v.CodigoEstadoCuenta < 0 || v.CodigoCuentaBanco <= 0 || string.IsNullOrWhiteSpace(v.NumeroEstadoCuenta) || v.NumeroEstadoCuenta.Trim().Length > 20 || !v.FechaDesde.HasValue || !v.FechaHasta.HasValue || v.FechaDesde > v.FechaHasta || !Money(v.SaldoInicial) || !Money(v.SaldoFinal) || !Key(v.CodigoEstadoCuenta, v.ClaveOperacion))
            return Task.FromResult(Invalid<CntManualSaveResponse>("Revise cuenta, numero, fechas y saldos (hasta dos decimales)."));
        return Save(v.UsuarioId, user, request, "ESTADO_SAVE", v.CodigoEstadoCuenta, 0, cmd => {
            Add(cmd,"p_CUENTA",OracleDbType.Int32,v.CodigoCuentaBanco); Add(cmd,"p_NUMERO",OracleDbType.Varchar2,v.NumeroEstadoCuenta.Trim());
            Add(cmd,"p_DESDE",OracleDbType.Date,v.FechaDesde.Value.Date); Add(cmd,"p_HASTA",OracleDbType.Date,v.FechaHasta.Value.Date);
            Add(cmd,"p_INICIAL",OracleDbType.Decimal,v.SaldoInicial); Add(cmd,"p_FINAL",OracleDbType.Decimal,v.SaldoFinal); Add(cmd,"p_CLAVE",OracleDbType.Varchar2,v.ClaveOperacion);
        });
    }
    public Task<ResultDto<CntManualSaveResponse>> GuardarDetalle(CntManualDetalleCommand v, ClaimsPrincipal user, HttpRequest request)
    {
        if (v.CodigoDetalleEdoCta < 0 || v.CodigoEstadoCuenta <= 0 || v.TipoTransaccionId <= 0 || !v.FechaTransaccion.HasValue || !Text(v.NumeroTransaccion,v.Descripcion) || !Money(v.Monto) || v.CodigoCheque < 0 || !Key(v.CodigoDetalleEdoCta,v.ClaveOperacion))
            return Task.FromResult(Invalid<CntManualSaveResponse>("Revise estado, tipo, referencia, fecha, descripcion y monto (hasta dos decimales)."));
        return Save(v.UsuarioId,user,request,"DETALLE_SAVE",v.CodigoDetalleEdoCta,v.CodigoEstadoCuenta,cmd => {
            Add(cmd,"p_ESTADO",OracleDbType.Int32,v.CodigoEstadoCuenta); Add(cmd,"p_TIPO",OracleDbType.Int32,v.TipoTransaccionId);
            Add(cmd,"p_NUMERO",OracleDbType.Varchar2,v.NumeroTransaccion.Trim()); Add(cmd,"p_FECHA",OracleDbType.Date,v.FechaTransaccion.Value.Date);
            Add(cmd,"p_DESCRIPCION",OracleDbType.Varchar2,v.Descripcion.Trim()); Add(cmd,"p_MONTO",OracleDbType.Decimal,v.Monto); Add(cmd,"p_CHEQUE",OracleDbType.Int32,CntDb.DbValue(v.CodigoCheque)); Add(cmd,"p_CLAVE",OracleDbType.Varchar2,v.ClaveOperacion);
        });
    }
    public Task<ResultDto<CntManualSaveResponse>> GuardarLibro(CntManualLibroCommand v, ClaimsPrincipal user, HttpRequest request)
    {
        if (v.CodigoDetalleLibro < 0 || v.CodigoLibro < 0 || v.CodigoCuentaBanco <= 0 || v.TipoDocumentoId <= 0 || !v.FechaLibro.HasValue || !Text(v.NumeroDocumento,v.Descripcion) || !Money(v.Monto) || v.CodigoCheque < 0 || !Key(v.CodigoDetalleLibro,v.ClaveOperacion))
            return Task.FromResult(Invalid<CntManualSaveResponse>("Revise cuenta, tipo, referencia, fecha, descripcion y monto (hasta dos decimales)."));
        return Save(v.UsuarioId,user,request,"LIBRO_SAVE",v.CodigoDetalleLibro,v.CodigoLibro,cmd => {
            Add(cmd,"p_CUENTA",OracleDbType.Int32,v.CodigoCuentaBanco); Add(cmd,"p_FECHA",OracleDbType.Date,v.FechaLibro.Value.Date); Add(cmd,"p_TIPO",OracleDbType.Int32,v.TipoDocumentoId);
            Add(cmd,"p_NUMERO",OracleDbType.Varchar2,v.NumeroDocumento.Trim()); Add(cmd,"p_DESCRIPCION",OracleDbType.Varchar2,v.Descripcion.Trim()); Add(cmd,"p_MONTO",OracleDbType.Decimal,v.Monto); Add(cmd,"p_CHEQUE",OracleDbType.Int32,CntDb.DbValue(v.CodigoCheque)); Add(cmd,"p_CLAVE",OracleDbType.Varchar2,v.ClaveOperacion);
        });
    }
}
