/*  ==================================================================
This is part two of the db configuration tasks, following SQL Config
This script will create all the code tables within the designated 
schema.  

NOTE: You do need to change the schema manually in two parts here:
1. In the @targetSchema variable, 
2. In the Cursor creation
=======================================================================*/

DECLARE @targetSchema nvarchar(50) = 'NCIC_2026_0630'
DECLARE @createdDate datetime2(0) = getDate()
DECLARE @createdBy bigint = -1

DECLARE @sql nvarchar(max)
DECLARE @sectionName nvarchar(max)
DECLARE @subSectionName nvarchar(max)
DECLARE @tblName nvarchar(255)

DECLARE table_cursor CURSOR FOR
	SELECT SectionName, SubSectionName, TableName
	FROM NCIC_2026_0630.NCICSectionToTableMap
	ORDER BY 3;

OPEN table_cursor

FETCH NEXT FROM table_cursor
INTO @sectionName, @subSectionName, @tblName

WHILE @@FETCH_STATUS = 0
BEGIN

;WITH Data AS (
	SELECT Code
		, CategoryCode
		, CategoryDescription
		, CASE WHEN CHARINDEX('(', [Description]) > 0
			THEN TRIM(LEFT([Description], CHARINDEX('(', [Description])-1))
			ELSE TRIM([Description])
		  END as [Description]
		, CASE WHEN CHARINDEX('(', [Description]) > 0
			THEN TRIM(SUBSTRING([Description], CHARINDEX('(', [Description]), 255))
			ELSE NULL
		  END as [Comment]
	FROM 
		NCIC_2026_0630.NCICCodes 
		WHERE SubSectionName like @subSectionName
), MaxLengths AS (
	SELECT 
		CodeLen = MAX(LEN(Code))
		, DescriptionLen = MAX(LEN([Description])) 
		, CategoryCodeLen = MAX(LEN(CategoryCode))
		, CategoryDescriptionLen = MAX(LEN(CategoryDescription))
	FROM Data
)
SELECT
	@sql = '
SET ANSI_NULLS ON
SET QUOTED_IDENTIFIER ON

IF EXISTS(SELECT 1 FROM INFORMATION_SCHEMA.Tables WHERE TABLE_SCHEMA = ''' + @targetSchema + ''' AND TABLE_NAME = ''' +  @tblName + ''')
DROP TABLE ' + QUOTENAME(@targetSchema) + '.' + QUOTENAME(@tblName) + '

CREATE TABLE ' + QUOTENAME(@targetSchema) + '.' + QUOTENAME(@tblName) + '(
	[Code] [nvarchar](' + CAST(CodeLen AS varchar) + ') NOT NULL
	, [Description] [nvarchar](' + CAST(DescriptionLen AS varchar) + ') NULL'	
	+ CASE 
			WHEN NOT CategoryCodeLen IS NULL THEN
'	
	, [CategoryCode] [nvarchar](' + CAST(CategoryCodeLen AS varchar) + ') NOT NULL
	, [CategoryDescription] [nvarchar](' + CAST(CategoryDescriptionLen as varchar) + ') NOT NULL'
			ELSE ''
		END + 
'	
	, [Comment] [nvarchar](max) NULL
	, [CreatedDate] [datetime2](0) NOT NULL DEFAULT(GetDate())
	, [CreatedBy] [bigint] NOT NULL
	, [ModifiedDate] [datetime2](0) NULL
	, [ModifiedBy] [bigint] NULL
 CONSTRAINT [PK_' + @tblName + '] PRIMARY KEY CLUSTERED 
(
	[Code] ASC ' +
	CASE WHEN NOT CategoryCodeLen IS NULL THEN '
	, [CategoryCode] ASC'
	ELSE '' 
	END + '
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY] TEXTIMAGE_ON [PRIMARY]

;WITH Data AS (
	SELECT Code
		, CategoryCode
		, CategoryDescription
		, CASE WHEN CHARINDEX(''('', [Description]) > 0
			THEN TRIM(LEFT([Description], CHARINDEX(''('', [Description])-1))
			ELSE TRIM([Description])
		END as [Description]
		, CASE WHEN CHARINDEX(''('', [Description]) > 0
			THEN TRIM(SUBSTRING([Description], CHARINDEX(''('', [Description]), 255))
			ELSE NULL
		END as [Comment]
		, ''' + CONVERT(varchar(19), @createdDate, 120) + ''' as [CreatedDate]
		, ' + CAST(@createdBy as varchar) + ' as [CreatedBy]
	FROM 
		' + QUOTENAME(@targetSchema) + '.NCICCodes WHERE SubSectionName like ''' + @subSectionName + '''
)
INSERT INTO ' + QUOTENAME(@targetSchema) + '.' + QUOTENAME(@tblName) + '([Code], [Description], ' 
	+ CASE 
			WHEN NOT CategoryCodeLen IS NULL THEN
				'[CategoryCode], [CategoryDescription],'
			ELSE ''
		END + '[Comment], [CreatedDate], [CreatedBy])
SELECT [Code], [Description], ' +
	+ CASE 
			WHEN NOT CategoryCodeLen IS NULL THEN
				'[CategoryCode], [CategoryDescription],'
			ELSE ''
		END + '[Comment], [CreatedDate], [CreatedBy] FROM Data
'
FROM 
	MaxLengths

--PRINT @sql
EXEC sp_ExecuteSql @sql

FETCH NEXT FROM table_cursor
INTO @sectionName, @subSectionName, @tblName

END

CLOSE table_cursor
DEALLOCATE table_cursor