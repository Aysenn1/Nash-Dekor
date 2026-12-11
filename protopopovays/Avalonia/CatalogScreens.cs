using System.Globalization;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;

namespace NashDekor;

public partial class MainWindow
{
    private static readonly CultureInfo PriceCulture = CultureInfo.GetCultureInfo("ru-RU");

    private async Task ShowCatalog()
    {
        var result = await database.CatalogAsync();
        RenderCatalog(result);
    }

    private void RenderCatalog(IReadOnlyList<Product> products)
    {
        StartPage("Список продукции", mainAction: Action("Добавить продукт", () => ShowProduct(), primary: true));
        foreach (var product in products)
            Page.Children.Add(ProductCard(product));
        if (products.Count == 0)
            Page.Children.Add(Text("В каталоге пока нет продукции."));
    }

    private Border ProductCard(Product product)
    {
        var identity = $"{product.Type} | {product.Name}";
        var description = new StackPanel
        {
            Spacing = 2,
            Children =
            {
                Text(identity, bold: true),
                Text($"Артикул  {product.Article}"),
                Text($"Минимальная стоимость для партнёра  {product.Price.ToString("N2", PriceCulture)} ₽"),
                Text($"Ширина рулона  {product.Width.ToString("N2", PriceCulture)} м"),
            },
        };
        var cost = Text($"{product.Cost.ToString("N2", PriceCulture)} ₽", bold: true);
        cost.Foreground = Accent;
        var price = new StackPanel
        {
            HorizontalAlignment = HorizontalAlignment.Right,
            Children = { Text("Себестоимость"), cost },
        };
        var content = new Grid { ColumnDefinitions = new ColumnDefinitions("*,Auto"), ColumnSpacing = 16 };
        Grid.SetColumn(price, 1);
        content.Children.Add(description);
        content.Children.Add(price);
        var edit = Action(identity, () => ShowProduct(product.Id));
        edit.Classes.Add("card");
        edit.Content = content;
        var materials = Action("Материалы", () => ShowMaterials(product.Id));
        materials.Margin = new Thickness(16, 2, 0, 10);
        return new Border
        {
            BorderBrush = Outline,
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(5),
            Child = new StackPanel { Children = { edit, materials } },
        };
    }

    private async Task ShowProduct(long? id = null)
    {
        var result = await database.GetProductFormAsync(id);
        var product = result.Values;
        StartPage(id is null ? "Добавление продукта" : "Редактирование продукта", Action("← Назад", ShowCatalog));
        var form = AddForm();
        form.Text("article", "Артикул", product.GetValueOrDefault("article", ""), 30);
        form.Select("product_type_id", "Тип продукции", result.Types, product.GetValueOrDefault("product_type_id", ""));
        form.Text("name", "Наименование", product.GetValueOrDefault("name", ""));
        form.Text("min_partner_price", "Минимальная стоимость для партнёра, ₽", product.GetValueOrDefault("min_partner_price", ""));
        form.Text("roll_width", "Ширина рулона, м", product.GetValueOrDefault("roll_width", ""));
        form.Panel.Children.Add(Action("Сохранить", async () =>
        {
            await database.SaveProductAsync(id, form.Values());
            await ShowCatalog();
            ShowNotice("Продукт сохранён.");
        }, primary: true));
    }

    private async Task ShowMaterials(long id)
    {
        var result = await database.GetMaterialsAsync(id);
        StartPage("Материалы продукта", Action("← Назад", ShowCatalog));
        Page.Children.Add(Text(result.ProductName, bold: true));
        if (result.Rows.Length == 0)
        {
            Page.Children.Add(Text("Для этого продукта пока не указаны материалы."));
            return;
        }

        Page.Children.Add(Table(["Материал", "Расход на одно изделие"], result.Rows));
    }

    private async Task ShowCalculator()
    {
        var result = await database.GetCalculatorAsync();
        StartPage("Расчёт материала", Action("← Назад", ShowCatalog));
        var form = AddForm();
        form.Select("product_type_id", "Тип продукции", result.ProductTypes);
        form.Select("material_type_id", "Тип материала", result.MaterialTypes);
        form.Text("product_count", "Количество изделий");
        form.Text("parameter_one", "Первый параметр продукции");
        form.Text("parameter_two", "Второй параметр продукции");
        form.Text("stock_quantity", "Количество материала на складе");

        var resultValue = Text("", bold: true);
        resultValue.FontSize = 32;
        resultValue.Foreground = Accent;

        var resultCard = new Border
        {
            Background = Secondary,
            Padding = new Thickness(16),
            CornerRadius = new CornerRadius(8),
            IsVisible = false,
            Child = new StackPanel
            {
                Spacing = 4,
                Children = { Text("Нужно закупить", bold: true), resultValue },
            },
        };

        form.Panel.Children.Add(Action("Рассчитать", async () =>
        {
            resultCard.IsVisible = false;
            var quantity = await database.CalculateAsync(form.Values());
            resultValue.Text = $"{quantity} ед.";
            resultCard.IsVisible = true;
        }, primary: true));

        form.Panel.Children.Add(resultCard);
    }
}
