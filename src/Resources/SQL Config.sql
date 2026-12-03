/*  ==================================================================
Is is Part one of the DB configuration utility for a Microsoft Sql Server
database.  This one will handle post import of the raw csv file data, and
make the appropriate pivot from raw to consistent and usable data.

This run is updated for the latest NCIC codes 06/30/2026 (20260630)
IF a newer version is in play, you will need to change to the
new date pattern

NOTE: This script creates dynamic sql that expects to run in totality 
once the initial variables are define.

Assumes will be run within the desired database scope and that
tables will be managed in a dedicated version schema such as:
    NCIC_2026_0630
====================================================================== */

-- SET UP OUR NEW Target Schema
DECLARE @schemaName nvarchar(max) = 'NCIC_2026_0630'
DECLARE @schemaNameQuoted nvarchar(max) = QUOTENAME(@schemaName)
DECLARE @sql nvarchar(max) = N'CREATE SCHEMA ' + @schemaNameQuoted

IF NOT EXISTS(SELECT * FROM INFORMATION_SCHEMA.SCHEMATA WHERE SCHEMA_NAME = @schemaName)
EXEC sp_ExecuteSql @sql

---- IF Needed to clean house...
--SET @sql = ''
--SELECT @sql +=
--'DROP TABLE ' + QUOTENAME(s.name) + '.' + QUOTENAME(t.name) + ';' + CHAR(13) + CHAR(10)
--FROM sys.tables t
--INNER JOIN sys.schemas s
--ON t.schema_id = s.schema_id
--WHERE s.name = @schemaName
--ORDER BY t.name;

--EXEC sp_executesql @sql;


-- Import using Task / Flat file import into new schema for this version
--      Adjust all string types to nvarchar(max), and all numbers to int for now.
--      Optionally update ints to other types when actual ranges are known.
-- NOTE: it will choose the same db file (NCICCodes) as the file name automatically - that's ok
SET @sql = '
-- 2: Post import Run to clean up these erroneous Category codes...
UPDATE '+ @schemaNameQuoted + '.NCICCodes SET [CategoryCode] = null, [CategoryDescription] = null WHERE [CategoryCode] like ''Sorted%''
UPDATE '+ @schemaNameQuoted + '.NCICCodes SET [CategoryCode] = null, [CategoryDescription] = null WHERE [CategoryCode] like ''Most Fr%''

-- NOTE FPC codes in subsection 1.7 do not match consistent pattern used elsewhere in the manual, and cannot be stored as such in here.
DELETE FROM ' + @schemaNameQuoted + '.NCICCodes WHERE SubSectionName like ''1.7%'''

EXEC sp_ExecuteSql @sql

-- Use Pivot alone to insert into new (wide) table NCICCodesTemp
SET @sql = '
IF EXISTS(SELECT 1 FROM INFORMATION_SCHEMA.Tables WHERE TABLE_SCHEMA = ''' + @schemaName + ''' AND TABLE_NAME = ''NCICCodesTemp'')
DROP TABLE ' + @schemaNameQuoted + '.NCICCodesTemp

SELECT
    [CodeSet],
    [SectionName],
    [SubSectionName],
    [CategoryCode],
    [CategoryDescription],
    [1] As [Code],
    [2] As [Description],
    [3] As [Comment]
    INTO ' + @schemaNameQuoted + '.NCICCodesTemp
FROM
(
    SELECT
        [CodeSet],
        [SectionName],
        [SubSectionName],
        [CategoryCode],
        [CategoryDescription],
        [FileLineNumber],
        [Column],
        [Value]
    FROM ' + @schemaNameQuoted + '.NCICCodes
) src
PIVOT
(
    MAX([Value])
    FOR [Column] IN
    (
        [1],
        [2],
        [3]
    )
) pvt
ORDER BY
    [SectionName], 
    [SubSectionName], 
    [CategoryCode], 
    [Code]

'
EXEC sp_ExecuteSql @sql

DECLARE @createSql nvarchar(max);

SET @sql = N'
;WITH Data AS
(
    SELECT
         MAX(LEN([CodeSet]))                AS CodeSetLen
        ,MAX(LEN([SectionName]))            AS SectionNameLen
        ,MAX(LEN([SubSectionName]))         AS SubSectionNameLen
        ,MAX(LEN([CategoryCode]))           AS CategoryCodeLen
        ,MAX(LEN([CategoryDescription]))    AS CategoryDescriptionLen
        ,MAX(LEN([Code]))                   AS CodeLen
        ,MAX(LEN([Description]))            AS DescriptionLen
        ,MAX(LEN([Comment]))                AS CommentLen
    FROM ' + @schemaNameQuoted + N'.NCICCodesTemp
)
SELECT @createSql =
N''SET ANSI_NULLS ON

SET QUOTED_IDENTIFIER ON

CREATE TABLE ' + @schemaNameQuoted + '.NCICCodesNew
(
    [Id] [int] IDENTITY(1,1) NOT NULL PRIMARY KEY,
    [CodeSet] [nvarchar]('' + CAST(ISNULL(CodeSetLen,10) AS varchar(10)) + '') NULL,
    [SectionName] [nvarchar]('' + CAST(ISNULL(SectionNameLen,25) AS varchar(10)) + '') NOT NULL,
    [SubSectionName] [nvarchar]('' + CAST(ISNULL(SubSectionNameLen, 25) AS varchar(10)) + '') NOT NULL,
    [CategoryCode] [nvarchar]('' + CAST(ISNULL(CategoryCodeLen, 2) AS varchar(10)) + '') NULL,
    [CategoryDescription] [nvarchar]('' + CAST(ISNULL(CategoryDescriptionLen, 100) AS varchar(10)) + '') NULL,
    [Code] [nvarchar]('' + CAST(ISNULL(CodeLen, 5) AS varchar(10)) + '') NULL,
    [Description] [nvarchar]('' + CAST(ISNULL(DescriptionLen, 100) AS varchar(10)) + '') NULL,
    [Comment] [nvarchar]('' + CAST(ISNULL(CommentLen, 100) AS varchar(10)) + '') NULL
)
ON [PRIMARY]''
FROM Data;
';

EXEC sp_executesql
    @sql,
    N'@createSql nvarchar(max) OUTPUT',
    @createSql OUTPUT;

EXEC sp_executesql @createSql;


SET @sql = '
-- Run this pivot to insert new values into new wide table
INSERT INTO ' + @schemaNameQuoted + '.NCICCodesNew (
    [CodeSet],
    [SectionName],
    [SubSectionName],
    [CategoryCode],
    [CategoryDescription],
    [Code],
    [Description],
    [Comment]
)
SELECT
    [CodeSet],
    [SectionName],
    [SubSectionName],
    [CategoryCode],
    [CategoryDescription],
    [1] As [Code],
    [2] As [Description],
    [3] As [Comment]
FROM
(
    SELECT
        [CodeSet],
        [SectionName],
        [SubSectionName],
        [CategoryCode],
        [CategoryDescription],
        [FileLineNumber],
        [Column],
        [Value]
    FROM ' + @schemaNameQuoted + '.NCICCodes
) src
PIVOT
(
    MAX([Value])
    FOR [Column] IN
    (
        [1],
        [2],
        [3]
    )
) pvt
ORDER BY
    [SectionName], 
    [SubSectionName], 
    [CategoryCode], 
    [Code]


-- Once verified, we can begin clean up:
IF EXISTS(SELECT [TABLE_NAME] FROM INFORMATION_SCHEMA.TABLES WHERE [TABLE_SCHEMA] = ''' + @schemaName + ''' AND [TABLE_NAME] = ''NCICCodesTemp'')
DROP TABLE ' + @schemaNameQuoted + '.NCICCodesTemp

-- Drop any existing raw legacy table for this version
IF EXISTS(SELECT [TABLE_NAME] FROM INFORMATION_SCHEMA.TABLES WHERE [TABLE_SCHEMA] = ''' + @schemaName + ''' AND [TABLE_NAME] = ''NCICCodesRaw'')
DROP TABLE ' + @schemaNameQuoted + '.NCICCodesRaw

-- Rename the deep import table to the versioned (raw) name
EXEC sp_rename ''' + @schemaName + '.NCICCodes'', ''NCICCodesRaw'';

-- Rename the newly created table to the proper version name
EXEC sp_rename ''' + @schemaName + '.NCICCodesNew'', ''NCICCodes''';

EXEC sp_executesql @sql

SET @sql = '
IF EXISTS (SELECT 1 FROM INFORMATION_SCHEMA.Tables WHERE TABLE_SCHEMA = ''' + @schemaName + ''' AND TABLE_NAME = ''NCICSectionToTableMap'')
DROP TABLE ' + @schemaNameQuoted + '.NCICSectionToTableMap

;WITH DistinctData AS
(
    SELECT DISTINCT
        SectionName,
        SubSectionName,
        TableName =
            REPLACE(TRIM(LEFT(SectionName, CHARINDEX(''Codes'', SectionName)-1)), '' '', ''_'')
            + ''_''
            + REPLACE(LEFT(SubSectionName, CHARINDEX('' - '', SubSectionName)), ''.'', ''_''),
        CodeStart = CHARINDEX(''('', SubSectionName)
    FROM NCIC_2026_0630.NCICCodes
    WHERE NOT SubsectionName LIKE ''%Usage''
), CodedData AS 
(
    SELECT 
        SectionName,
        SubSectionName,
        TableName,
        CodeStart,
        CodeEnd = CHARINDEX('')'', SubSectionName, CodeStart)
    FROM DistinctData
)
SELECT
    Id = ROW_NUMBER() OVER (ORDER BY SectionName, SubSectionName),
    SectionName,
    SubSectionName,
    TableName = TRIM(TableName) + CASE WHEN CodeStart > 0 THEN
                                ''_'' + TRIM(REPLACE(REPLACE(SUBSTRING(SubSectionName, CodeStart+1, CodeEnd-CodeStart-1),'','',''''),'' '',''_''))
                            ELSE ''''
                            END
INTO ' + @schemaName + '.NCICSectionToTableMap
FROM CodedData;'

EXEC sp_executesql @sql

SET @sql = '
ALTER TABLE ' + @schemaNameQuoted + '.NCICSectionToTableMap
ALTER COLUMN [Id] bigint NOT NULL;'

EXEC sp_executesql @sql

SET @sql = '
ALTER TABLE NCIC_2026_0630.NCICSectionToTableMap
ADD CONSTRAINT PK_NCICSectionToTableMap 
PRIMARY KEY CLUSTERED ([Id] ASC);'

EXEC sp_executesql @sql



