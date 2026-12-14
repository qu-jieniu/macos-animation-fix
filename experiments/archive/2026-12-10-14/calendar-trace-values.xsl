<?xml version="1.0"?>
<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<xsl:output method="text" encoding="UTF-8"/>
<xsl:key name="by-id" match="*[@id]" use="@id"/>
<xsl:template match="/">
  <xsl:for-each select="//schema/col">
    <xsl:if test="position()!=1"><xsl:text>&#9;</xsl:text></xsl:if>
    <xsl:value-of select="mnemonic"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="//row">
    <xsl:for-each select="*">
      <xsl:if test="position()!=1"><xsl:text>&#9;</xsl:text></xsl:if>
      <xsl:variable name="v" select="self::*[not(@ref)] | key('by-id',@ref)"/>
      <xsl:choose>
        <xsl:when test="$v/text()[normalize-space(.)!='']"><xsl:value-of select="normalize-space($v/text())"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="$v/@fmt"/></xsl:otherwise>
      </xsl:choose>
    </xsl:for-each>
    <xsl:text>&#10;</xsl:text>
  </xsl:for-each>
</xsl:template>
</xsl:stylesheet>
