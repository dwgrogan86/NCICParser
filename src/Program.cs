using NCICParser.Services;
using System.Diagnostics;
using System.Diagnostics.CodeAnalysis;

namespace NCICParser;

[ExcludeFromCodeCoverage]
class Program
{
    static string? ConvertPdfToText(string filePath, string pdf2textPath)
    {
        // Update to your local path...
        const string LAYOUT_ARG = "-layout";

        string? returnValue = null;
        filePath = (filePath ?? string.Empty).Trim();

        string txtFile = Path.ChangeExtension(filePath, "txt");
        ProcessStartInfo psi = new(pdf2textPath);
        psi.Arguments = $"{LAYOUT_ARG} \"{filePath}\" \"{txtFile}\"";

        try
        {
            Process.Start(psi);
            returnValue = txtFile;
        }
        catch (Exception ex)
        {
            Console.WriteLine($"Conversion Exception: {ex.Message}");
        }

        return returnValue;
    }

    /// <summary>
    /// Main entry point to program
    /// </summary>
    static void Main(string[] args)
    {
        if (args.Length != 2)
        {
            Console.WriteLine("ncicparser.exe \"[pdf fqn]\" \"[pdf2text path]\"");
            return;
        }

        string pdfPath = (args[0] ?? string.Empty).Trim();
        string pdf2textPath = (args[1] ?? string.Empty).Trim();

        if (pdfPath.Length == 0 || ! File.Exists(pdfPath))
        {
            Console.WriteLine($"Invalid PDF File Name: \"{pdfPath}\"");
            return;
        }

        if (pdf2textPath.Length == 0 || !File.Exists(pdf2textPath))
        {
            Console.WriteLine($"pdf2text Not Found at: \"{pdf2textPath}\"");
            return;
        }

        Console.WriteLine($"PDF Path: \"{pdfPath}\"");
        Console.WriteLine($"pdf2text: \"{pdf2textPath}\"");

        string? outputTxtFile = ConvertPdfToText(pdfPath, pdf2textPath);
        if (outputTxtFile is null)
        {
            Console.WriteLine("Failed to Create Text File");
            return;
        }

        // Current Path to the NCIC Code text file.
        // NOTE: This should be extracted from the available national NCIC code pdf file
        //       prior to processing with this utility. Both the pdf and extracted text
        //       file are provided in this solution.
        string dateEoPString = Constants.PDF_FILE_DATE_2026;

        // Create the parser, injecting the reader
        var parser = new Parser(new NCICFileReader());

        // Parse the file returning all sections
        Console.WriteLine($"Parsing: \"{outputTxtFile}\"");
        var sections = parser.Parse(outputTxtFile, dateEoPString);

        // Export parsed content to csv files.
        new CsvExporter().GenerateFiles(sections, AppContext.BaseDirectory);
        Console.WriteLine($"Parsing Complete!");

        Process.Start(new ProcessStartInfo
        {
            FileName = outputTxtFile,
            UseShellExecute = true,
        });
    }
}
