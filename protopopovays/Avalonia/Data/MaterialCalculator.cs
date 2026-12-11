using System.Numerics;

namespace NashDekor;

internal static class MaterialCalculator
{
    public static BigInteger Calculate(
        long count, decimal first, decimal second, decimal coefficient, decimal defectRate, decimal stock)
    {
        if (count <= 0 || first <= 0 || second <= 0 || coefficient <= 0
            || defectRate is < 0 or > 1 || stock < 0)
            return -1;

        var (a, aScale) = Parts(first);
        var (b, bScale) = Parts(second);
        var (type, typeScale) = Parts(coefficient);
        var (withDefect, defectScale) = Parts(1 + defectRate);
        var (available, stockScale) = Parts(stock);

        var required = a * b * type * withDefect * count;
        var requiredScale = aScale + bScale + typeScale + defectScale;
        var scale = Math.Max(requiredScale, stockScale);

        // Выравниваем дробные знаки до вычитания и округляем только итог.
        var shortage = required * BigInteger.Pow(10, scale - requiredScale)
                     - available * BigInteger.Pow(10, scale - stockScale);
        if (shortage <= 0)
            return 0;
        var denominator = BigInteger.Pow(10, scale);
        return (shortage + denominator - 1) / denominator;
    }

    private static (BigInteger Value, int Scale) Parts(decimal value)
    {
        var bits = decimal.GetBits(value);
        var integer = (BigInteger)(uint)bits[0]
                    | ((BigInteger)(uint)bits[1] << 32)
                    | ((BigInteger)(uint)bits[2] << 64);
        return (integer, (bits[3] >> 16) & 0xFF);
    }
}
