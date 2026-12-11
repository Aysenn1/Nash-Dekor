using System.Globalization;
using MySqlConnector;

namespace NashDekor;

internal sealed record Product(
    long Id, string Type, string Name, string Article, decimal Price, decimal Width, decimal Cost);

internal sealed record ProductForm(Dictionary<string, string> Values, Choice[] Types);

internal sealed record ProductMaterials(string ProductName, string[][] Rows);

internal sealed record CalculatorForm(Choice[] ProductTypes, Choice[] MaterialTypes);

internal sealed partial class Database
{
    public Task<IReadOnlyList<Product>> CatalogAsync() => ReadCatalogAsync(
        connectionString ?? throw new FormException("Сначала подключитесь к MySQL."));

    private static async Task<IReadOnlyList<Product>> ReadCatalogAsync(string settings)
    {
        await using var connection = await OpenAsync(settings);
        var products = await QueryAsync(connection, """
            SELECT p.id, t.name AS product_type, p.name, p.article, p.min_partner_price, p.roll_width
            FROM products AS p
            JOIN product_types AS t ON t.id = p.product_type_id
            ORDER BY p.id
            """);
        var materials = await QueryAsync(connection, """
            SELECT pm.product_id, pm.quantity, m.unit_price
            FROM product_materials AS pm
            JOIN materials AS m ON m.id = pm.material_id
            """);
        var totals = materials.GroupBy(row => Number(row["product_id"])).ToDictionary(
            group => group.Key,
            group => group.Sum(row => Amount(row["quantity"]) * Amount(row["unit_price"])));

        return products.Select(row =>
        {
            var id = Number(row["id"]);
            var cost = decimal.Round(totals.GetValueOrDefault(id), 2, MidpointRounding.AwayFromZero);
            return new Product(
                id, StringValue(row["product_type"]), StringValue(row["name"]), StringValue(row["article"]),
                Amount(row["min_partner_price"]), Amount(row["roll_width"]), cost);
        }).ToArray();
    }

    private static async Task<Dictionary<string, object?>> GetProductAsync(MySqlConnection connection, long id)
    {
        var products = await QueryAsync(connection, """
            SELECT id, product_type_id, name, article, min_partner_price, roll_width
            FROM products
            WHERE id = @p0
            """, [id]);
        return products.SingleOrDefault() ?? throw new FormException("Продукт отсутствует. Обновите список продукции.");
    }

    private static Choice[] ReadChoices(IEnumerable<Dictionary<string, object?>> rows, string label = "name") =>
        rows.Select(row => new Choice(StringValue(row["id"]), StringValue(row[label]))).ToArray();

    public async Task<ProductForm> GetProductFormAsync(long? id)
    {
        await using var connection = await OpenAsync();
        var types = await QueryAsync(connection, "SELECT id, name FROM product_types ORDER BY id");
        var values = id is long key
            ? (await GetProductAsync(connection, key)).ToDictionary(item => item.Key, item => StringValue(item.Value))
            : new Dictionary<string, string>();
        return new ProductForm(values, ReadChoices(types));
    }

    public async Task SaveProductAsync(long? id, IReadOnlyDictionary<string, string> input)
    {
        var article = Value(input, "article");
        var name = Value(input, "name");
        if (article.Length is < 1 or > 30)
            throw new FormException("Введите артикул длиной от 1 до 30 символов.");
        if (name.Length is < 1 or > 255)
            throw new FormException("Введите наименование длиной от 1 до 255 символов.");
        var type = PositiveInteger(Value(input, "product_type_id"), "Тип продукции");
        var price = DecimalValue(Value(input, "min_partner_price"), "Минимальная стоимость", 10, 2);
        var width = DecimalValue(Value(input, "roll_width"), "Ширина рулона", 6, 2);

        await using var connection = await OpenAsync();
        var types = await QueryAsync(connection, "SELECT id FROM product_types WHERE id = @p0", [type]);
        if (types.Count == 0)
            throw new FormException("Выберите существующий тип продукции из списка.");

        if (id is null)
        {
            await ExecuteAsync(connection, """
                INSERT INTO products (product_type_id, name, article, min_partner_price, roll_width)
                VALUES (@p0, @p1, @p2, @p3, @p4)
                """, [type, name, article, price, width]);
            return;
        }
        var updated = await ExecuteAsync(connection, """
            UPDATE products
            SET product_type_id = @p0, name = @p1, article = @p2, min_partner_price = @p3, roll_width = @p4
            WHERE id = @p5
            """, [type, name, article, price, width, id]);
        if (updated == 0)
            throw new FormException("Продукт отсутствует. Обновите список продукции.");
    }

    public async Task<ProductMaterials> GetMaterialsAsync(long id)
    {
        await using var connection = await OpenAsync();
        var product = await GetProductAsync(connection, id);
        var rows = await QueryAsync(connection, """
            SELECT m.name, pm.quantity, m.unit_name
            FROM product_materials AS pm
            JOIN materials AS m ON m.id = pm.material_id
            WHERE pm.product_id = @p0
            ORDER BY m.name
            """, [id]);
        return new ProductMaterials(
            StringValue(product["name"]),
            rows.Select(row =>
            {
                var quantity = Amount(row["quantity"]).ToString("0.####", Russian);
                return new[] { StringValue(row["name"]), $"{quantity} {StringValue(row["unit_name"])}" };
            }).ToArray());
    }

    public async Task<CalculatorForm> GetCalculatorAsync()
    {
        await using var connection = await OpenAsync();
        var products = await QueryAsync(connection, "SELECT id, name FROM product_types ORDER BY id");
        var materials = await QueryAsync(connection, "SELECT id, name FROM material_types ORDER BY id");
        return new CalculatorForm(ReadChoices(products), ReadChoices(materials));
    }

    public async Task<string> CalculateAsync(IReadOnlyDictionary<string, string> input)
    {
        var productType = PositiveInteger(Value(input, "product_type_id"), "Тип продукции");
        var materialType = PositiveInteger(Value(input, "material_type_id"), "Тип материала");
        var count = PositiveInteger(Value(input, "product_count"), "Количество изделий");
        var first = DecimalValue(Value(input, "parameter_one"), "Первый параметр продукции", 10, 8, nonzero: true);
        var second = DecimalValue(Value(input, "parameter_two"), "Второй параметр продукции", 10, 8, nonzero: true);
        var stock = DecimalValue(Value(input, "stock_quantity"), "Количество материала на складе", 10, 8);

        await using var connection = await OpenAsync();
        var products = await QueryAsync(connection, "SELECT coefficient FROM product_types WHERE id = @p0", [productType]);
        var materials = await QueryAsync(connection, "SELECT defect_rate FROM material_types WHERE id = @p0", [materialType]);
        if (products.Count == 0 || materials.Count == 0)
            throw new FormException("Проверьте выбранные типы продукции и материала, затем повторите расчёт.");

        var coefficient = Amount(products[0]["coefficient"]);
        var defectRate = Amount(materials[0]["defect_rate"]);
        return MaterialCalculator.Calculate(count, first, second, coefficient, defectRate, stock)
            .ToString(CultureInfo.InvariantCulture);
    }
}
