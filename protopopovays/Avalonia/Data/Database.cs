using System.Globalization;
using System.Text.RegularExpressions;
using MySqlConnector;

namespace NashDekor;

internal sealed partial class Database
{
    private static readonly CultureInfo Russian = CultureInfo.GetCultureInfo("ru-RU");
    private string? connectionString;

    public async Task<IReadOnlyList<Product>> ConnectAsync(
        string host, string port, string user, string password)
    {
        host = host.Trim();
        user = user.Trim();
        if (host.Length == 0 || host.Any(char.IsWhiteSpace))
            throw new FormException("Введите адрес MySQL, например 127.0.0.1.");
        if (user.Length == 0)
            throw new FormException("Введите имя пользователя MySQL.");
        if (!ushort.TryParse(port, NumberStyles.None, CultureInfo.InvariantCulture, out var portNumber)
            || portNumber == 0)
            throw new FormException("Номер порта должен быть от 1 до 65535.");

        var settings = new MySqlConnectionStringBuilder
        {
            Server = host,
            Port = portNumber,
            UserID = user,
            Password = password,
            Database = "protopopovays",
            ConnectionTimeout = 5,
            DefaultCommandTimeout = 15,
            Pooling = false,
            TreatTinyAsBoolean = false,
        };
        var catalog = await ReadCatalogAsync(settings.ConnectionString);
        connectionString = settings.ConnectionString;
        return catalog;
    }

    public void Disconnect() => connectionString = null;

    private Task<MySqlConnection> OpenAsync() => OpenAsync(
        connectionString ?? throw new FormException("Сначала подключитесь к MySQL."));

    private static async Task<MySqlConnection> OpenAsync(string settings)
    {
        var connection = new MySqlConnection(settings);
        try
        {
            await connection.OpenAsync();
            return connection;
        }
        catch
        {
            await connection.DisposeAsync();
            throw;
        }
    }

    private static MySqlCommand Command(
        MySqlConnection connection, string sql, object?[] values, MySqlTransaction? transaction = null)
    {
        var command = connection.CreateCommand();
        command.CommandText = sql;
        command.Transaction = transaction;
        for (var index = 0; index < values.Length; index++)
            command.Parameters.AddWithValue($"@p{index}", values[index] ?? DBNull.Value);
        return command;
    }

    private static async Task<List<Dictionary<string, object?>>> QueryAsync(
        MySqlConnection connection, string sql, object?[]? values = null, MySqlTransaction? transaction = null)
    {
        await using var command = Command(connection, sql, values ?? [], transaction);
        await using var reader = await command.ExecuteReaderAsync();
        var rows = new List<Dictionary<string, object?>>();
        while (await reader.ReadAsync())
        {
            var row = new Dictionary<string, object?>();
            for (var index = 0; index < reader.FieldCount; index++)
                row.Add(reader.GetName(index), reader.IsDBNull(index) ? null : reader.GetValue(index));
            rows.Add(row);
        }
        return rows;
    }

    private static async Task<int> ExecuteAsync(
        MySqlConnection connection, string sql, object?[] values, MySqlTransaction? transaction = null)
    {
        await using var command = Command(connection, sql, values, transaction);
        return await command.ExecuteNonQueryAsync();
    }

    private static long Number(object? value) => Convert.ToInt64(value, CultureInfo.InvariantCulture);

    private static decimal Amount(object? value) => Convert.ToDecimal(value, CultureInfo.InvariantCulture);

    private static string StringValue(object? value) =>
        Convert.ToString(value, CultureInfo.InvariantCulture) ?? "";

    private static string Value(IReadOnlyDictionary<string, string> input, string key) =>
        (input.GetValueOrDefault(key) ?? "").Trim();

    private static long PositiveInteger(string value, string label)
    {
        if (Regex.IsMatch(value, @"\A[0-9]{1,10}\z") && long.TryParse(value, out var number) && number > 0)
            return number;
        throw new FormException($"Поле «{label}» должно содержать целое число больше нуля.");
    }

    private static decimal DecimalValue(
        string value, string label, int integers, int decimals, bool nonzero = false)
    {
        var pattern = $@"\A[0-9]{{1,{integers}}}([.,][0-9]{{1,{decimals}}})?\z";
        if (!Regex.IsMatch(value, pattern))
        {
            throw new FormException(
                $"Поле «{label}» должно содержать неотрицательное число до {integers} цифр перед " +
                $"разделителем и до {decimals} после него.");
        }
        var number = decimal.Parse(value.Replace(',', '.'), CultureInfo.InvariantCulture);
        if (nonzero && number == 0)
            throw new FormException($"Поле «{label}» должно быть больше нуля.");
        return number;
    }

    public static string Explain(MySqlException error) => error.Number switch
    {
        1045 => "MySQL не принял пользователя или пароль. Используйте данные из рабочего подключения Workbench.",
        1044 or 1142 or 1370 => "Этому пользователю MySQL не хватает прав для работы с базой protopopovays.",
        1049 => "База protopopovays не найдена. Если её ещё нет, выполните «База данных.sql» на этом сервере.",
        1146 or 1305 or 1356 => "Не хватает таблицы или представления. Проверьте, какие скрипты базы были импортированы.",
        1062 => "Такая запись уже существует. Проверьте номер, ИНН или выбранную связь.",
        1451 or 1452 or 3819 => "Проверьте значения и связанные записи. Сохранение не выполнено.",
        0 or 1042 or 2002 or 2003 or 2005 or 2006 or 2013 or 2055 =>
            "Нет связи с MySQL. Проверьте адрес, порт и то, что сервер запущен.",
        _ => $"MySQL вернул ошибку №{error.Number}. Проверьте настройки сервера и повторите действие.",
    };
}

internal sealed class FormException(string message) : Exception(message);

internal sealed record Choice(string Value, string Label)
{
    public override string ToString() => Label;
}
