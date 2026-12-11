using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.Layout;

namespace NashDekor;

public partial class MainWindow
{
    private Task ShowSections()
    {
        StartPage("Разделы", Action("← К продукции", ShowCatalog));
        var groups = Sections.All.GroupBy(item => item.Value.Group);
        foreach (var group in groups)
        {
            var links = new WrapPanel { ItemSpacing = 8, LineSpacing = 6 };
            foreach (var item in group)
            {
                links.Children.Add(Action(item.Value.Title, () => ShowSection(item.Key)));
            }
            var heading = Text(group.Key, bold: true);
            heading.FontSize = 26;
            Page.Children.Add(new Border
            {
                BorderBrush = Outline,
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(5),
                Padding = new Thickness(14, 7),
                Child = new StackPanel { Spacing = 5, Children = { heading, links } },
            });
        }
        return Task.CompletedTask;
    }

    private async Task ShowSection(string table)
    {
        var result = await database.ReadSectionAsync(table);
        var add = result.Mode == "read" ? null : Action("Добавить запись", () => ShowRecord(table), primary: true);
        StartPage(result.Title, Action("← Разделы", ShowSections), add);
        if (result.Rows.Length == 0)
        {
            Page.Children.Add(Text("В этом разделе пока нет записей."));
            return;
        }

        Func<int, Button>? edit = result.Mode == "edit"
            ? index => Action("Изменить", () => ShowRecord(table, result.Rows[index].Id))
            : null;
        Page.Children.Add(Table(result.Columns, result.Rows.Select(row => row.Values), edit));
    }

    private async Task ShowRecord(string table, long? id = null)
    {
        var result = await database.GetRecordFormAsync(table, id);
        var action = id is null ? "новая запись" : "редактирование";
        StartPage($"{result.Title} · {action}", Action("← Назад", () => ShowSection(table)));
        var form = AddForm();
        foreach (var entry in result.Fields)
        {
            var field = entry.Field;
            if (field.Kind == "select")
            {
                form.Select(field.Name, field.Label, entry.Choices, entry.Value, field.Required);
                continue;
            }

            var hint = field.Kind switch
            {
                "date" => "ГГГГ-ММ-ДД",
                "datetime-local" => "ГГГГ-ММ-ДД ЧЧ:ММ",
                _ => null,
            };
            form.Text(field.Name, field.Label, entry.Value, field.Length, hint, multiline: field.Kind == "textarea");
        }
        form.Panel.Children.Add(Action("Сохранить", async () =>
        {
            await database.SaveRecordAsync(table, id, form.Values());
            await ShowSection(table);
            ShowNotice("Запись сохранена.");
        }, primary: true));
    }

    private static Control Table(string[] columns, IEnumerable<string[]> rows, Func<int, Button>? edit = null)
    {
        var grid = new StackPanel { MinWidth = columns.Length * 115 + (edit is null ? 0 : 105) };
        var headings = edit is null ? columns : [.. columns, "Действие"];
        grid.Children.Add(TableRow(headings, title: true));
        var index = 0;
        foreach (var row in rows)
        {
            grid.Children.Add(TableRow(row, edit: edit?.Invoke(index)));
            index++;
        }

        return new ScrollViewer
        {
            HorizontalScrollBarVisibility = ScrollBarVisibility.Auto,
            VerticalScrollBarVisibility = ScrollBarVisibility.Disabled,
            Content = grid,
        };
    }

    private static Border TableRow(string[] cells, bool title = false, Button? edit = null)
    {
        var columns = string.Join(",", Enumerable.Repeat("*", cells.Length + (edit is null ? 0 : 1)));
        var grid = new Grid { ColumnDefinitions = new ColumnDefinitions(columns), ColumnSpacing = 8 };
        for (var index = 0; index < cells.Length; index++)
        {
            var label = Text(string.IsNullOrEmpty(cells[index]) ? "—" : cells[index], title);
            label.VerticalAlignment = VerticalAlignment.Center;
            Grid.SetColumn(label, index);
            grid.Children.Add(label);
        }
        if (edit is not null)
        {
            Grid.SetColumn(edit, cells.Length);
            grid.Children.Add(edit);
        }

        return new Border
        {
            Background = title ? Secondary : null,
            BorderBrush = Outline,
            BorderThickness = new Thickness(1, title ? 1 : 0, 1, 1),
            Padding = new Thickness(10, 5),
            Child = grid,
        };
    }
}
