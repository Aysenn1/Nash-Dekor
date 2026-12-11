using System.Data;
using System.Globalization;
using System.Text.RegularExpressions;
using MySqlConnector;

namespace NashDekor;

internal sealed record SectionRow(long Id, string[] Values);
internal sealed record SectionList(string Title, string Mode, string[] Columns, SectionRow[] Rows);
internal sealed record RecordField(SectionField Field, string Value, Choice[] Choices);
internal sealed record RecordForm(string Title, RecordField[] Fields);

internal sealed partial class Database
{
    public async Task<SectionList> ReadSectionAsync(string table)
    {
        var section = GetSection(table);
        var fields = section.Mode == "edit" ? section.Fields.Take(4).ToArray() : section.Fields;
        await using var connection = await OpenAsync();
        var options = await FieldChoicesAsync(connection, fields);
        var records = await QueryAsync(connection, $"SELECT * FROM `{table}` ORDER BY id DESC");
        var rows = records.Select(row => new SectionRow(
            Number(row["id"]),
            fields.Select(field => Display(field, row[field.Name], options[field.Name])).ToArray()
        )).ToArray();
        return new SectionList(section.Title, section.Mode, fields.Select(field => field.Label).ToArray(), rows);
    }

    public async Task<RecordForm> GetRecordFormAsync(string table, long? id)
    {
        var section = EditableSection(table, id);
        await using var connection = await OpenAsync();
        var options = await FieldChoicesAsync(connection, section.Fields);
        var record = new Dictionary<string, object?>();
        if (id is long recordId)
        {
            var matches = await QueryAsync(connection, $"SELECT * FROM `{table}` WHERE id = @p0", [recordId]);
            record = matches.SingleOrDefault() ?? throw new FormException("Запись не найдена. Вернитесь в список.");
        }

        var fields = section.Fields.Select(field => new RecordField(
            field, Display(field, record.GetValueOrDefault(field.Name), options[field.Name], forForm: true),
            options[field.Name])).ToArray();
        return new RecordForm(section.Title, fields);
    }

    public async Task SaveRecordAsync(string table, long? id, IReadOnlyDictionary<string, string> input)
    {
        var section = EditableSection(table, id);
        await using var connection = await OpenAsync();
        var options = await FieldChoicesAsync(connection, section.Fields);
        var values = section.Fields.ToDictionary(
            field => field.Name,
            field => Parse(field, Value(input, field.Name), options[field.Name]));
        ValidateRelatedFields(table, values);

        if (table is "material_movements" or "product_movements")
        {
            await using var transaction = await connection.BeginTransactionAsync(IsolationLevel.ReadCommitted);
            await ValidateMovementAsync(connection, transaction, table, values);
            await WriteRecordAsync(connection, table, id, values, transaction);
            await transaction.CommitAsync();
            return;
        }

        await WriteRecordAsync(connection, table, id, values);
    }

    private static SectionDefinition GetSection(string table) =>
        Sections.All.GetValueOrDefault(table) ?? throw new FormException("Раздел не найден.");

    private static SectionDefinition EditableSection(string table, long? id)
    {
        var section = GetSection(table);
        if (section.Mode == "read" || (id is not null && section.Mode != "edit"))
            throw new FormException("Для этой записи редактирование недоступно.");
        return section;
    }

    private static async Task<Dictionary<string, Choice[]>> FieldChoicesAsync(
        MySqlConnection connection, IEnumerable<SectionField> fields)
    {
        var options = new Dictionary<string, Choice[]>();
        foreach (var field in fields)
        {
            if (field.Reference is not { } reference)
            {
                options.Add(field.Name, field.Options ?? []);
                continue;
            }

            var sql = $"SELECT id, `{reference.Column}` AS label FROM `{reference.Table}`";
            object?[] parameters = [];
            if (reference.Role is not null)
            {
                sql += " WHERE job_role = @p0";
                parameters = [reference.Role];
            }
            var rows = await QueryAsync(connection, sql + " ORDER BY label, id", parameters);
            options.Add(field.Name, ReadChoices(rows, "label"));
        }
        return options;
    }

    private static object? Parse(SectionField field, string input, Choice[] choices)
    {
        if (input.Length > field.Length)
            throw new FormException($"Сократите поле «{field.Label}» до {field.Length} символов.");
        if (input.Length == 0)
        {
            if (field.Required)
                throw new FormException($"Заполните поле «{field.Label}».");
            return null;
        }
        switch (field.Kind)
        {
            case "select":
                if (!choices.Any(choice => choice.Value == input))
                    throw new FormException($"Выберите доступное значение для поля «{field.Label}».");
                return field.Reference is null ? input : long.Parse(input, CultureInfo.InvariantCulture);
            case "int" when input == "0":
                return 0L;
            case "int":
            case "positive_int":
                var number = PositiveInteger(input, field.Label);
                if (number > uint.MaxValue)
                    throw new FormException($"Введите меньшее число в поле «{field.Label}».");
                return number;
            case "decimal":
            case "positive_decimal":
                return DecimalValue(
                    input, field.Label, field.IntegerPlaces, field.DecimalPlaces,
                    nonzero: field.Kind == "positive_decimal");
            case "date":
            case "datetime-local":
                var formats = field.Kind == "date"
                    ? new[] { "yyyy-MM-dd" }
                    : ["yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss"];
                if (!DateTime.TryParseExact(input, formats, CultureInfo.InvariantCulture, DateTimeStyles.None, out var date)
                    || date.Year < 1000)
                    throw new FormException($"Проверьте дату в поле «{field.Label}».");
                return date;
            case "tax_number" when !Regex.IsMatch(input, @"\A(?:[0-9]{10}|[0-9]{12})\z"):
                throw new FormException("Укажите ИНН из 10 или 12 цифр.");
            case "email" when !Regex.IsMatch(input, @"\A[^@\s]+@[^@\s.]+(?:\.[^@\s.]+)+\z"):
                throw new FormException("Проверьте адрес электронной почты.");
            default:
                return input;
        }
    }

    private static string Display(SectionField field, object? value, Choice[] choices, bool forForm = false)
    {
        if (value is DateTime date)
        {
            var format = field.Kind == "date"
                ? (forForm ? "yyyy-MM-dd" : "dd.MM.yyyy")
                : (forForm ? "yyyy-MM-dd HH:mm:ss" : "dd.MM.yyyy HH:mm");
            return date.ToString(format, CultureInfo.InvariantCulture);
        }
        if (value is decimal number)
            return number.ToString(Russian);

        var text = StringValue(value);
        return field.Kind == "select" && !forForm
            ? choices.FirstOrDefault(choice => choice.Value == text)?.Label ?? text
            : text;
    }

    private static void ValidateRelatedFields(string table, IReadOnlyDictionary<string, object?> values)
    {
        if (table == "orders")
        {
            var created = (DateTime)values["created_on"]!;
            var deposit = values["deposit_paid_on"] as DateTime?;
            var paid = values["paid_on"] as DateTime?;
            if (deposit < created || paid < (deposit ?? created))
                throw new FormException("Проверьте даты создания заявки, предоплаты и полной оплаты.");
        }
        if (table == "equipment_permissions" && values["expires_on"] is DateTime expires
            && expires < (DateTime)values["approved_on"]!)
            throw new FormException("Дата окончания допуска должна быть не раньше даты выдачи.");
        if (table == "product_details" && values["gross_weight"] is decimal gross
            && values["net_weight"] is decimal net && gross < net)
            throw new FormException("Масса с упаковкой должна быть не меньше массы без упаковки.");
    }

    private static async Task ValidateMovementAsync(
        MySqlConnection connection, MySqlTransaction transaction, string table,
        IReadOnlyDictionary<string, object?> values)
    {
        var movement = StringValue(values["movement_type"]);
        var amount = Amount(values["quantity"]);
        if (table == "product_movements")
        {
            var product = values["product_id"];
            await QueryAsync(connection, "SELECT id FROM products WHERE id = @p0 FOR UPDATE", [product], transaction);
            var inventory = await QueryAsync(connection, "SELECT on_hand FROM product_inventory WHERE id = @p0",
                [product], transaction);
            var stock = inventory.SingleOrDefault();
            if (stock is null || (movement == "shipment" && amount > Amount(stock["on_hand"])))
                throw new FormException("На складе недостаточно готовой продукции для выбытия.");
            return;
        }

        var material = values["material_id"];
        var supplier = values["supplier_id"];
        if (movement == "receipt")
        {
            if (supplier is null || values["batch_id"] is not null)
                throw new FormException("Для поступления укажите поставщика и оставьте поле партии пустым.");
            var links = await QueryAsync(connection, """
                SELECT id FROM material_suppliers WHERE supplier_id = @p0 AND material_id = @p1
                """, [supplier, material], transaction);
            if (links.Count == 0)
                throw new FormException("Сначала свяжите поставщика с материалом в разделе «Материалы поставщиков».");
        }
        else if (supplier is not null)
        {
            throw new FormException("Поставщик указывается только для поступления материала.");
        }

        await QueryAsync(connection, "SELECT id FROM materials WHERE id = @p0 FOR UPDATE", [material], transaction);
        var balances = await QueryAsync(connection, "SELECT available, reserved FROM material_inventory WHERE id = @p0",
            [material], transaction);
        var balance = balances.SingleOrDefault() ?? throw new FormException("Материал не найден.");
        if ((movement is "reserve" or "writeoff") && amount > Amount(balance["available"]))
            throw new FormException("Доступного остатка материала не хватает для операции.");
        if ((movement is "release" or "issue") && amount > Amount(balance["reserved"]))
            throw new FormException("В резерве недостаточно материала для операции.");
    }

    private static async Task WriteRecordAsync(
        MySqlConnection connection, string table, long? id,
        IReadOnlyDictionary<string, object?> values, MySqlTransaction? transaction = null)
    {
        // Имена таблиц и столбцов берём из Sections. Значения идут параметрами.
        var columns = values.Keys.Select(name => $"`{name}`").ToArray();
        var parameters = columns.Select((_, index) => $"@p{index}").ToArray();
        if (id is null)
        {
            await ExecuteAsync(connection,
                $"INSERT INTO `{table}` ({string.Join(", ", columns)}) VALUES ({string.Join(", ", parameters)})",
                values.Values.ToArray(), transaction);
            return;
        }

        var assignments = columns.Select((column, index) => $"{column} = {parameters[index]}");
        var updated = await ExecuteAsync(connection,
            $"UPDATE `{table}` SET {string.Join(", ", assignments)} WHERE id = @p{columns.Length}",
            [.. values.Values, id], transaction);
        if (updated == 0)
            throw new FormException("Запись не найдена. Вернитесь в список.");
    }
}
